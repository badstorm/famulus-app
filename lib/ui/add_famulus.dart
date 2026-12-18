// Adding an agent: its address and the owner's password, used once to get this computer's token.
import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../brand/theme.dart';
import '../state/app_state.dart';
import 'common.dart';

Future<void> showAddFamulus(BuildContext context) {
  final app = AppScope.of(context);
  return showDialog<void>(context: context, builder: (_) => AppScope(state: app, child: const AddFamulusDialog()));
}

class AddFamulusDialog extends StatefulWidget {
  const AddFamulusDialog({super.key});

  @override
  State<AddFamulusDialog> createState() => _AddFamulusDialogState();
}

class _AddFamulusDialogState extends State<AddFamulusDialog> {
  final url = TextEditingController();
  final password = TextEditingController();
  String? error;
  bool busy = false;

  @override
  void dispose() {
    url.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> add() async {
    if (busy) return;
    final l = context.l;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await AppScope.of(context).addAgent(url.text, password.text);
      if (mounted) Navigator.of(context).pop();
    } on AddAgentFailure catch (f) {
      setState(() => error = switch (f.reason) {
            AddAgentError.wrongPassword => l.errWrongPassword,
            AddAgentError.defaultPassword => l.errDefaultPassword,
            AddAgentError.unreachable => l.errUnreachable,
            AddAgentError.alreadyAdded => l.errAlreadyAdded(f.detail),
            AddAgentError.tooMany => l.errTooMany,
            AddAgentError.other => f.detail,
          });
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final t = context.tokens;
    return AlertDialog(
      title: Text(l.addFamulus),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l.addFamulusLede, style: TextStyle(fontSize: 13, color: t.muted)),
            const SizedBox(height: 16),
            TextField(
              key: const Key('url'),
              controller: url,
              autofocus: true,
              decoration: InputDecoration(labelText: l.address, hintText: 'https://famulus.example.com'),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('password'),
              controller: password,
              obscureText: true,
              onSubmitted: (_) => add(),
              decoration: InputDecoration(labelText: l.password),
            ),
            if (busy) const Padding(padding: EdgeInsets.only(top: 12), child: LoadingNote()),
            if (error != null && !busy) ErrorNote(error!),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(l.cancel)),
        FilledButton(onPressed: busy ? null : add, child: Text(busy ? l.adding : l.add)),
      ],
    );
  }
}
