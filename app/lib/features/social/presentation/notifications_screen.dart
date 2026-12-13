import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../data/social_repository.dart';
import 'social_widgets.dart';

const _icons = {
  'friend': Icons.person_add_alt,
  'party': Icons.groups,
  'vow': Icons.handshake_outlined,
  'duel': Icons.sports_kabaddi,
  'rival': Icons.trending_up,
};

/// Bell icon for the app bar, with an unread dot.
class NotificationsBell extends ConsumerWidget {
  const NotificationsBell({super.key, required this.onOpen});
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = (ref.watch(notificationsProvider).value ?? const []).where((n) => !n.read).length;
    return IconButton(
      tooltip: 'Notifications',
      onPressed: onOpen,
      icon: Badge(
        isLabelVisible: unread > 0,
        backgroundColor: HsColors.danger,
        label: Text('$unread'),
        child: const Icon(Icons.notifications_none),
      ),
    );
  }
}

class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  @override
  void initState() {
    super.initState();
    // Mark as read once they've been seen (the list keeps its "new" dots until next open).
    Future(() async {
      await ref.read(notificationsProvider.future).catchError((_) => const <AppNotification>[]);
      await ref.read(socialRepositoryProvider).markRead().catchError((_) {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final list = ref.watch(notificationsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('NOTIFICATIONS')),
      body: list.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(errorText(e))),
        data: (l) => l.isEmpty
            ? const Center(child: Text('Nothing yet.', style: TextStyle(color: HsColors.textDim)))
            : ListView(children: [
                for (final n in l)
                  ListTile(
                    leading: Icon(_icons[n.kind] ?? Icons.notifications_none, color: n.read ? HsColors.textDim : HsColors.cyan),
                    title: Text(n.title, style: TextStyle(fontWeight: n.read ? FontWeight.w400 : FontWeight.w700)),
                    subtitle: n.body.isEmpty ? null : Text(n.body, style: const TextStyle(color: HsColors.textDim)),
                    trailing: Text(ago(n.at), style: const TextStyle(color: HsColors.textDim, fontSize: 12)),
                  ),
              ]),
      ),
    );
  }
}
