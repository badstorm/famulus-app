// A request answered in place: an approval (Approve / Reject plus a note) or the agent's questions.
import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../brand/theme.dart';
import '../state/agent.dart';
import 'common.dart';

class DecisionCard extends StatefulWidget {
  const DecisionCard({super.key, required this.session, required this.request, this.onOpenRun});

  final AgentSession session;
  final OwnerRequest request;
  /// Opens the request's run; null on the run's own page.
  final VoidCallback? onOpenRun;

  @override
  State<DecisionCard> createState() => _DecisionCardState();
}

class _DecisionCardState extends State<DecisionCard> {
  final note = TextEditingController();
  final Map<String, Set<String>> chosen = {};
  final Map<String, TextEditingController> texts = {};
  bool busy = false;

  @override
  void dispose() {
    note.dispose();
    for (final c in texts.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController textFor(String id) => texts.putIfAbsent(id, TextEditingController.new);

  Future<void> submit(List<OwnerAnswer> answers) async {
    setState(() => busy = true);
    try {
      await widget.session.answer(widget.request, answers);
    } catch (exc) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$exc')));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void decide(String value) => submit([OwnerAnswer(id: 'decision', values: [value], text: note.text)]);

  void answerQuestions() => submit([
        for (final q in widget.request.questions)
          OwnerAnswer(id: q.id, values: (chosen[q.id] ?? {}).toList(), text: textFor(q.id).text),
      ]);

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.l;
    final r = widget.request;
    final kind = r.approval ? l.kindApproval : l.kindQuestion;
    final head = '$kind · ${originLabel(r.origin)} · ${timeLabel(context, r.createdAt)}';
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      decoration: BoxDecoration(color: t.panel, border: Border.all(color: t.line), borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Text(head.toUpperCase(), style: context.label),
            const Spacer(),
            if (widget.onOpenRun != null) LinkButton(l.openRun, onPressed: widget.onOpenRun!),
          ]),
          const SizedBox(height: 6),
          if (r.approval) ..._approval(context) else ..._questions(context),
        ],
      ),
    );
  }

  List<Widget> _approval(BuildContext context) {
    final t = context.tokens;
    final l = context.l;
    final q = widget.request.questions.isEmpty ? null : widget.request.questions.first;
    return [
      Text(q?.question ?? widget.request.message, style: const TextStyle(fontWeight: FontWeight.w600)),
      if ((q?.detail ?? '').trim().isNotEmpty) _Excerpt(q!.detail!),
      const SizedBox(height: 10),
      Row(
        children: [
          FilledButton(onPressed: busy ? null : () => decide('approve'), child: Text(l.approve)),
          const SizedBox(width: 8),
          OutlinedButton(onPressed: busy ? null : () => decide('reject'), child: Text(l.reject)),
          const SizedBox(width: 10),
          Expanded(child: TextField(controller: note, decoration: InputDecoration(hintText: l.note, fillColor: t.bg))),
        ],
      ),
    ];
  }

  List<Widget> _questions(BuildContext context) {
    final t = context.tokens;
    final l = context.l;
    final r = widget.request;
    return [
      if (r.message.trim().isNotEmpty) Text(r.message, style: TextStyle(color: t.muted, fontSize: 13)),
      for (final q in r.questions) ...[
        const SizedBox(height: 6),
        Text(q.question, style: const TextStyle(fontWeight: FontWeight.w600)),
        if ((q.detail ?? '').trim().isNotEmpty) _Excerpt(q.detail!),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final o in q.options)
              ChoiceChip(
                label: Text(o.label),
                selected: chosen[q.id]?.contains(o.value) ?? false,
                showCheckmark: false,
                onSelected: (on) => setState(() {
                  final set = chosen.putIfAbsent(q.id, () => <String>{});
                  if (!q.multiple) set.clear();
                  on ? set.add(o.value) : set.remove(o.value);
                }),
              ),
          ],
        ),
        const SizedBox(height: 8),
        TextField(controller: textFor(q.id), decoration: InputDecoration(hintText: q.options.isEmpty ? l.answerHint : l.note, fillColor: t.bg)),
      ],
      const SizedBox(height: 10),
      Align(alignment: Alignment.centerLeft, child: FilledButton(onPressed: busy ? null : answerQuestions, child: Text(l.send))),
    ];
  }
}

class _Excerpt extends StatelessWidget {
  const _Excerpt(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.only(left: 10),
      decoration: BoxDecoration(border: Border(left: BorderSide(color: t.line, width: 2))),
      child: Text(text, maxLines: 6, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: t.muted)),
    );
  }
}
