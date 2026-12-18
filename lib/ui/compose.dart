// Writing to the agent: a new task on the home, a follow-up on a run. Text, files attached, Send.
import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../brand/theme.dart';
import 'common.dart';

/// The agent takes 20 MB of files at most with one message.
const maxAttachmentBytes = 20 * 1024 * 1024;

class ComposeBox extends StatefulWidget {
  const ComposeBox({super.key, required this.hint, required this.onSend, this.autofocus = false});

  final String hint;

  /// Sends the text and the files; the box empties when it completes, and keeps them when it throws.
  final Future<void> Function(String text, List<Attachment> attachments) onSend;
  final bool autofocus;

  @override
  State<ComposeBox> createState() => _ComposeBoxState();
}

class _ComposeBoxState extends State<ComposeBox> {
  final text = TextEditingController();
  final List<Attachment> files = [];
  bool sending = false;

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  int get _bytes => files.fold(0, (n, f) => n + f.bytes.length);

  Future<void> attach() async {
    final picked = await openFiles();
    if (picked.isEmpty) return;
    final added = <Attachment>[];
    for (final f in picked) {
      added.add(Attachment(name: f.name, bytes: await f.readAsBytes(), mimeType: f.mimeType));
    }
    if (!mounted) return;
    final total = _bytes + added.fold(0, (n, f) => n + f.bytes.length);
    if (total > maxAttachmentBytes) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.l.tooHeavy(sizeLabel(maxAttachmentBytes)))));
      return;
    }
    setState(() => files.addAll(added));
  }

  Future<void> send() async {
    final value = text.text.trim();
    if (value.isEmpty || sending) return;
    setState(() => sending = true);
    try {
      await widget.onSend(value, List.of(files));
      if (!mounted) return;
      text.clear();
      setState(() => files.clear());
    } catch (exc) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$exc')));
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.l;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CallbackShortcuts(
          // Ctrl+Enter sends; Enter alone starts a new line.
          bindings: {
            const SingleActivator(LogicalKeyboardKey.enter, control: true): send,
            const SingleActivator(LogicalKeyboardKey.enter, meta: true): send,
          },
          child: TextField(
            controller: text,
            autofocus: widget.autofocus,
            minLines: 2,
            maxLines: 8,
            keyboardType: TextInputType.multiline,
            decoration: InputDecoration(hintText: widget.hint),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  TextButton.icon(
                    onPressed: sending ? null : attach,
                    icon: const Icon(Icons.attach_file, size: 16),
                    label: Text(l.attach),
                  ),
                  for (final f in files)
                    InputChip(
                      label: Text('${f.name} · ${sizeLabel(f.bytes.length)}', style: context.mono.copyWith(color: t.text)),
                      onDeleted: sending ? null : () => setState(() => files.remove(f)),
                      deleteIcon: const Icon(Icons.close, size: 14),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            if (sending) ...[SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: t.muted)), const SizedBox(width: 10)],
            FilledButton(onPressed: sending ? null : send, child: Text(l.send)),
          ],
        ),
      ],
    );
  }
}
