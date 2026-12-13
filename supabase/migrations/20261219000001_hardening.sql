-- Wrap-up hardening (defense in depth; RLS already blocked these):
-- reference tables are read-only for clients, and signed-out visitors can't call helper functions.
revoke insert, update, delete, truncate, references, trigger on public.areas, public.cities from anon, authenticated;
revoke execute on function public.pkt_today(), public.level_from_xp(bigint, integer), public.rank_for_level(integer),
  public.xp_for_level(integer, integer) from public, anon;
grant execute on function public.pkt_today(), public.level_from_xp(bigint, integer), public.rank_for_level(integer),
  public.xp_for_level(integer, integer) to authenticated;
