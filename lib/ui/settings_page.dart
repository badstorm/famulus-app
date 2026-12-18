// General settings: this app's language and theme, and the owner's password and device tokens.
import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../app.dart';
import '../brand/theme.dart';
import '../state/agent.dart';
import 'common.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.session});

  final AgentSession session;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  List<DeviceToken>? deviceList;
  String? devicesError;
  bool devicesLoading = true;
  final currentPassword = TextEditingController();
  final newPassword = TextEditingController();
  bool changingPassword = false;
  String? passwordError;

  @override
  void initState() {
    super.initState();
    loadDevices();
  }

  @override
  void dispose() {
    currentPassword.dispose();
    newPassword.dispose();
    super.dispose();
  }

  Future<void> loadDevices() async {
    setState(() {
      devicesLoading = true;
      devicesError = null;
    });
    try {
      final got = await widget.session.api.tokens();
      if (!mounted) return;
      setState(() {
        deviceList = got;
        devicesLoading = false;
      });
    } catch (exc) {
      if (!mounted) return;
      setState(() {
        devicesError = '$exc';
        devicesLoading = false;
      });
    }
  }

  Future<void> changePassword() async {
    final current = currentPassword.text;
    final next = newPassword.text;
    if (current.isEmpty || next.isEmpty) {
      setState(() => passwordError = context.l.ownerPasswordLede);
      return;
    }
    setState(() {
      changingPassword = true;
      passwordError = null;
    });
    try {
      await widget.session.api.changePassword(current: current, password: next);
      if (!mounted) return;
      currentPassword.clear();
      newPassword.clear();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.l.passwordChanged)));
    } catch (exc) {
      if (mounted) setState(() => passwordError = '$exc');
    } finally {
      if (mounted) setState(() => changingPassword = false);
    }
  }

  Future<void> revoke(DeviceToken token) async {
    final before = deviceList;
    setState(() {
      deviceList = [
        for (final t in before ?? const <DeviceToken>[]) t.id == token.id ? t.copyWith(revokedAt: DateTime.now()) : t,
      ];
    });
    try {
      await widget.session.api.revokeToken(token.id);
    } catch (exc) {
      if (mounted) {
        setState(() => deviceList = before);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$exc')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = context.tokens;
    final l = context.l;
    final s = app.settings;
    final session = widget.session;
    return ListView(
      padding: const EdgeInsets.fromLTRB(32, 22, 32, 32),
      children: [
        PageTitle(l.settingsGeneral, lede: l.generalLede),
        const SizedBox(height: 18),
        SectionLabel(l.thisApp),
        Text(l.thisAppLede, style: TextStyle(fontSize: 13, color: t.muted)),
        const SizedBox(height: 12),
        Wrap(
          spacing: 24,
          runSpacing: 12,
          children: [
            _Select(
              key: const Key('language'),
              label: l.language,
              value: s.language,
              options: {'system': l.languageSystem, 'it': 'Italiano', 'en': 'English'},
              onChanged: (v) => app.setSettings(s.copyWith(language: v)),
            ),
            _Select(
              key: const Key('theme'),
              label: l.theme,
              value: s.theme,
              options: {'system': l.themeSystem, 'dark': l.themeDark, 'light': l.themeLight},
              onChanged: (v) => app.setSettings(s.copyWith(theme: v)),
            ),
          ],
        ),
        const SizedBox(height: 14),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 504),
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
                value: s.notifications,
                onChanged: (v) => app.setSettings(s.copyWith(notifications: v)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 30),
        SectionLabel(l.ownerPassword),
        Text(l.ownerPasswordLede, style: TextStyle(fontSize: 13, color: t.muted)),
        const SizedBox(height: 8),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                key: const Key('current-password'),
                controller: currentPassword,
                obscureText: true,
                decoration: InputDecoration(labelText: l.currentPassword),
              ),
              const SizedBox(height: 8),
              TextField(
                key: const Key('new-password'),
                controller: newPassword,
                obscureText: true,
                decoration: InputDecoration(labelText: l.newPassword),
              ),
              if (passwordError != null) Padding(padding: const EdgeInsets.only(top: 8), child: ErrorNote(passwordError!)),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton(
                  key: const Key('change-password'),
                  onPressed: changingPassword ? null : changePassword,
                  child: Text(l.changePassword),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 30),
        SectionLabel(l.devices),
        Text(l.devicesLede, style: TextStyle(fontSize: 13, color: t.muted)),
        const SizedBox(height: 6),
        if (devicesLoading)
          const LoadingNote()
        else if (devicesError != null)
          ErrorNote(devicesError!, onRetry: loadDevices)
        else if ((deviceList ?? const <DeviceToken>[]).isEmpty)
          EmptyNote(l.noDevices)
        else
          Column(
            children: [
              for (final token in deviceList!)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                  decoration: BoxDecoration(border: Border(bottom: BorderSide(color: t.line))),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              [token.device, if (token.id == session.agent.tokenId) l.thisDevice].join(' · '),
                              style: const TextStyle(fontWeight: FontWeight.w500),
                            ),
                            Text(
                              [
                                l.deviceCreated(timeLabel(context, token.createdAt)),
                                if (token.revokedAt != null)
                                  l.deviceRevoked(timeLabel(context, token.revokedAt!))
                                else if (token.lastUsedAt != null)
                                  l.deviceLastUsed(timeLabel(context, token.lastUsedAt!))
                                else
                                  l.deviceNeverUsed,
                              ].join(' · '),
                              style: TextStyle(fontSize: 12, color: t.muted),
                            ),
                          ],
                        ),
                      ),
                      if (token.active && token.id != session.agent.tokenId)
                        LinkButton(l.revoke, onPressed: () => revoke(token)),
                    ],
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

class _Select extends StatelessWidget {
  const _Select({super.key, required this.label, required this.value, required this.options, required this.onChanged});

  final String label;
  final String value;
  final Map<String, String> options;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 240,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(fontSize: 13, color: context.tokens.muted)),
          const SizedBox(height: 4),
          DropdownButtonFormField<String>(
            initialValue: value,
            isExpanded: true,
            style: Theme.of(context).textTheme.bodyMedium,
            items: [for (final e in options.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
            onChanged: (v) => v == null ? null : onChanged(v),
          ),
        ],
      ),
    );
  }
}
