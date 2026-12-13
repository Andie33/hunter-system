// Sends a web push to one player's devices. Called by the database (pg_net) when a row lands in
// public.notifications. Authenticated with a shared secret header (PUSH_HOOK_SECRET); the payload
// already holds the subscriptions, so this function never reads the database. Dead subscriptions
// (404/410) are deleted with the service role.
import webpush from "npm:web-push@3.6.7";

const env = (k: string) => Deno.env.get(k) ?? "";

webpush.setVapidDetails(env("VAPID_SUBJECT"), env("VAPID_PUBLIC_KEY"), env("VAPID_PRIVATE_KEY"));

type Sub = { endpoint: string; p256dh: string; auth: string };

Deno.serve(async (req) => {
  if (req.method !== "POST" || req.headers.get("x-hook-secret") !== env("PUSH_HOOK_SECRET")) {
    return new Response("forbidden", { status: 403 });
  }
  const { subs, title, body, kind } = await req.json() as { subs: Sub[]; title: string; body: string; kind: string };
  const payload = JSON.stringify({ title, body, kind });
  let sent = 0;
  for (const s of subs ?? []) {
    try {
      await webpush.sendNotification({ endpoint: s.endpoint, keys: { p256dh: s.p256dh, auth: s.auth } }, payload, { TTL: 6 * 3600 });
      sent++;
    } catch (e) {
      const code = (e as { statusCode?: number }).statusCode;
      if (code === 404 || code === 410) {
        const key = env("SUPABASE_SERVICE_ROLE_KEY");
        await fetch(`${env("SUPABASE_URL")}/rest/v1/push_subscriptions?endpoint=eq.${encodeURIComponent(s.endpoint)}`, {
          method: "DELETE",
          headers: { apikey: key, Authorization: `Bearer ${key}` },
        });
      }
    }
  }
  return Response.json({ sent });
});
