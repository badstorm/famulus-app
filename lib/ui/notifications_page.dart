// The updates the owner received from the agent and its modules, newest first; an unread one is bold, and one tied
// to a run opens it.
import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../app.dart';
import '../brand/theme.dart';
import '../l10n/app_localizations.dart';
import '../state/agent.dart';
import '../state/app_state.dart';
import 'common.dart';

class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key, required this.session});

  final AgentSession session;

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  bool busy = false;

  Future<void> readAll() async {
    setState(() => busy = true);
    try {
      await widget.session.markAllRead();
    } catch (exc) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$exc')));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final s = widget.session;
    return ListView(
      padding: const EdgeInsets.fromLTRB(32, 22, 32, 32),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(child: PageTitle(l.navNotifications, lede: l.notificationsPageLede)),
            if (s.unread > 0) LinkButton(l.markAllRead, onPressed: busy ? () {} : readAll),
          ],
        ),
        const SizedBox(height: 14),
        if (s.notifications.isEmpty) EmptyNote(l.noNotifications),
        for (final n in s.notifications) _NotificationRow(session: s, notification: n),
      ],
    );
  }
}

class _NotificationRow extends StatelessWidget {
  const _NotificationRow({required this.session, required this.notification});

  final AgentSession session;
  final AppNotification notification;

  String _source(AppLocalizations l) =>
      notification.source == 'agent' ? l.sourceAgent : originLabel(notification.source);

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = context.tokens;
    final l = context.l;
    final n = notification;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () async {
          try {
            await session.markRead(n);
          } catch (exc) {
            if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$exc')));
          }
          if (!context.mounted) return;
          if (n.runId != null) app.openRun(n.runId!);
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: t.line))),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 82, child: Text(timeLabel(context, n.createdAt), style: context.mono)),
              SizedBox(width: 100, child: Text(_source(l), maxLines: 1, overflow: TextOverflow.ellipsis, style: context.mono)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  n.text,
                  style: TextStyle(fontWeight: n.unread ? FontWeight.w600 : FontWeight.w400),
                ),
              ),
              const SizedBox(width: 12),
              Padding(
                padding: const EdgeInsets.only(top: 5),
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: n.unread ? t.leaf : Colors.transparent),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The compact notifications list in the top bar's bell menu: recent updates, mark all read and a link to the page.
class NotificationsMenu extends StatelessWidget {
  const NotificationsMenu({super.key, required this.session, required this.onClose});

  final AgentSession session;

  /// Closes the menu (it is an overlay child, not a route).
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final l = context.l;
    final t = context.tokens;
    return SizedBox(
      width: 420,
      child: ListenableBuilder(
        listenable: session,
        builder: (context, _) {
          final items = session.notifications.take(8).toList();
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 10, 6),
                child: Row(
                  children: [
                    Expanded(child: Text(l.navNotifications, style: Theme.of(context).textTheme.titleSmall)),
                    if (session.unread > 0)
                      LinkButton(
                        l.markAllRead,
                        onPressed: () async {
                          try {
                            await session.markAllRead();
                          } catch (exc) {
                            if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$exc')));
                          }
                        },
                      ),
                  ],
                ),
              ),
              if (items.isEmpty)
                Padding(padding: const EdgeInsets.fromLTRB(12, 4, 12, 12), child: EmptyNote(l.noNotifications))
              else
                Column(
                  children: [
                    for (final n in items)
                      NotificationMenuRow(notification: n, onTap: () {
                        onClose();
                        app.go(AppPage.notifications);
                      }),
                  ],
                ),
              Divider(height: 1, color: t.line),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () {
                      onClose();
                      app.go(AppPage.notifications);
                    },
                    child: Text(l.notificationsSeeAll),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// One notification in the bell menu: source, date and unread dot on top, the message on two lines below.
class NotificationMenuRow extends StatelessWidget {
  const NotificationMenuRow({super.key, required this.notification, required this.onTap});

  final AppNotification notification;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.l;
    final n = notification;
    final source = n.source == 'agent' ? l.sourceAgent : originLabel(n.source);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: t.line))),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: Text(source, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.mono.copyWith(fontSize: 11))),
                  Text(timeLabel(context, n.createdAt), style: context.mono.copyWith(fontSize: 11)),
                  const SizedBox(width: 8),
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: n.unread ? t.leaf : Colors.transparent),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                n.text,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13, fontWeight: n.unread ? FontWeight.w600 : FontWeight.w400, height: 1.35),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
