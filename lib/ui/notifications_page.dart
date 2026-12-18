// The updates the owner received from the agent and its modules, newest first; an unread one is bold, and one tied
// to a run opens it.
import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../app.dart';
import '../brand/theme.dart';
import '../l10n/app_localizations.dart';
import '../state/agent.dart';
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
    final app = AppScope.of(context);
    final l = context.l;
    final s = widget.session;
    final settings = app.settings;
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
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l.notifications, style: Theme.of(context).textTheme.titleSmall),
                    Text(l.notificationsLede, style: Theme.of(context).textTheme.bodySmall),
                  ],
                ),
              ),
              Switch(
                key: const Key('notifications'),
                value: settings.notifications,
                onChanged: (v) => app.setSettings(settings.copyWith(notifications: v)),
              ),
            ],
          ),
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
          if (context.mounted && n.runId != null) app.openRun(n.runId!);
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
