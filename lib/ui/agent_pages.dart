// The agent's log and the cloud consultations: what the API serves of the last runs' activity and of the questions
// sent to a cloud model, allowed or refused.
import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../brand/theme.dart';
import '../state/agent.dart';
import 'common.dart';

class LogsPage extends StatefulWidget {
  const LogsPage({super.key, required this.session});

  final AgentSession session;

  @override
  State<LogsPage> createState() => _LogsPageState();
}

class _LogsPageState extends State<LogsPage> {
  List<String>? lines;
  String? error;
  bool loading = true;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final got = await widget.session.api.logs(lines: 300);
      if (!mounted) return;
      setState(() {
        lines = got;
        loading = false;
      });
    } catch (exc) {
      if (mounted) {
        setState(() {
          error = '$exc';
          loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final t = context.tokens;
    final list = lines ?? const <String>[];
    return ListView(
      padding: const EdgeInsets.fromLTRB(32, 22, 32, 32),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(child: PageTitle(l.navLogs, lede: l.logsLede)),
            LinkButton(l.refresh, onPressed: loading ? () {} : load),
          ],
        ),
        const SizedBox(height: 14),
        if (loading) const LoadingNote(),
        if (error != null) ErrorNote(error!, onRetry: load),
        if (!loading && error == null && list.isEmpty) EmptyNote(l.noLogs),
        if (list.isNotEmpty)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: t.panel, border: Border.all(color: t.line), borderRadius: BorderRadius.circular(10)),
            child: SelectableText(
              list.join('\n'),
              style: context.mono.copyWith(fontSize: 12, color: t.text),
            ),
          ),
      ],
    );
  }
}

class ConsultationsPage extends StatefulWidget {
  const ConsultationsPage({super.key, required this.session});

  final AgentSession session;

  @override
  State<ConsultationsPage> createState() => _ConsultationsPageState();
}

class _ConsultationsPageState extends State<ConsultationsPage> {
  List<Consultation>? items;
  String? error;
  bool loading = true;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final got = await widget.session.api.consultations(limit: 50);
      if (!mounted) return;
      setState(() {
        items = got;
        loading = false;
      });
    } catch (exc) {
      if (mounted) {
        setState(() {
          error = '$exc';
          loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final t = context.tokens;
    final list = items ?? const <Consultation>[];
    return ListView(
      padding: const EdgeInsets.fromLTRB(32, 22, 32, 32),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(child: PageTitle(l.navConsultations, lede: l.consultationsLede)),
            LinkButton(l.refresh, onPressed: loading ? () {} : load),
          ],
        ),
        const SizedBox(height: 14),
        if (loading) const LoadingNote(),
        if (error != null) ErrorNote(error!, onRetry: load),
        if (!loading && error == null && list.isEmpty) EmptyNote(l.noConsultations),
        for (final item in list)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: t.line))),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: 82, child: Text(timeLabel(context, item.createdAt), style: context.mono)),
                SizedBox(width: 90, child: Text(item.status, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.mono)),
                SizedBox(width: 90, child: Text(item.source, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.mono)),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(item.question, style: const TextStyle(fontWeight: FontWeight.w500)),
                      if ((item.reasons ?? '').isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text('${l.consultWhy}: ${item.reasons}', style: TextStyle(fontSize: 12, color: t.muted)),
                        ),
                      if ((item.answer ?? '').isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text('${l.consultAnswer}: ${item.answer}', style: TextStyle(fontSize: 13, color: t.text)),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
