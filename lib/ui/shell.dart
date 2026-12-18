// The window: desktop shell with top bar and sidebar, or mobile shell with app bar and drawer; shared pages.
import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../brand/logo.dart';
import '../brand/theme.dart';
import '../l10n/app_localizations.dart';
import '../state/app_state.dart';
import '../state/agent.dart';
import 'about_page.dart';
import 'activity_page.dart';
import 'add_famulus.dart';
import 'agent_pages.dart';
import 'common.dart';
import 'home_page.dart';
import 'lists_page.dart';
import 'modules_page.dart';
import 'notifications_page.dart';
import 'run_page.dart';
import 'settings_page.dart';

/// From this width the desktop shell (sidebar and full top bar) is used.
const double desktopBreakpoint = 900;

class Shell extends StatelessWidget {
  const Shell({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final session = app.current;
    if (!app.loaded) return const Scaffold(body: SizedBox.shrink());
    if (session == null) return const Scaffold(body: Welcome());
    return LayoutBuilder(
      builder: (context, constraints) {
        final Widget shell = constraints.maxWidth >= desktopBreakpoint
            ? DesktopShell(app: app, session: session)
            : MobileShell(app: app, session: session);
        return app.window.wrapShell(shell);
      },
    );
  }
}

List<(AppPage, IconData, String)> navItems(AppLocalizations l) => [
      (AppPage.home, Icons.home_outlined, l.navHome),
      (AppPage.activity, Icons.timeline, l.navActivity),
      (AppPage.files, Icons.description_outlined, l.navFiles),
      (AppPage.workspaces, Icons.folder_outlined, l.navWorkspaces),
      (AppPage.skills, Icons.menu_book_outlined, l.navSkills),
      (AppPage.consultations, Icons.cloud_outlined, l.navConsultations),
    ];

Widget _page(AppState app, AgentSession session) => ListenableBuilder(
      listenable: session,
      builder: (context, _) => switch (app.page) {
        AppPage.home => HomePage(session: session),
        AppPage.activity => ActivityPage(session: session),
        AppPage.files => FilesPage(key: ValueKey('files:${session.agent.id}'), session: session),
        AppPage.workspaces => WorkspacesPage(key: ValueKey('workspaces:${session.agent.id}'), session: session),
        AppPage.skills => SkillsPage(session: session),
        AppPage.settings => SettingsPage(session: session),
        AppPage.modules => ModulesPage(session: session),
        AppPage.about => AboutPage(session: session),
        AppPage.notifications => NotificationsPage(session: session),
        AppPage.logs => LogsPage(session: session),
        AppPage.consultations => ConsultationsPage(session: session),
        AppPage.run => RunPage(key: ValueKey('${session.agent.id}:${app.runId}'), session: session, runId: app.runId!),
      },
    );

class DesktopShell extends StatelessWidget {
  const DesktopShell({super.key, required this.app, required this.session});

  final AppState app;
  final AgentSession session;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          TopBar(app: app, session: session),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Sidebar(app: app, session: session),
                Expanded(child: _page(app, session)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class MobileShell extends StatelessWidget {
  const MobileShell({super.key, required this.app, required this.session});

  final AppState app;
  final AgentSession session;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.l;
    return Scaffold(
      backgroundColor: t.bg,
      appBar: AppBar(
        backgroundColor: t.panel,
        foregroundColor: t.text,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        titleSpacing: 0,
        leading: Builder(
          builder: (context) => IconButton(
            key: const Key('mobile-menu'),
            tooltip: MaterialLocalizations.of(context).openAppDrawerTooltip,
            icon: Icon(Icons.menu, size: 21, color: t.muted),
            onPressed: () => Scaffold.of(context).openDrawer(),
          ),
        ),
        title: AgentMenu(app: app, session: session),
        actions: [
          IconButton(
            key: const Key('mobile-search'),
            tooltip: l.search,
            icon: Icon(Icons.search, size: 21, color: t.muted),
            onPressed: () => _showSearch(context, app, session),
          ),
          NotificationsBell(app: app, session: session),
          SettingsMenu(app: app),
          const SizedBox(width: 4),
        ],
        bottom: PreferredSize(preferredSize: const Size.fromHeight(1), child: Container(height: 1, color: t.line)),
      ),
      drawer: _MobileDrawer(app: app, session: session),
      body: _page(app, session),
    );
  }

  Future<void> _showSearch(BuildContext context, AppState app, AgentSession session) async {
    final query = await showDialog<String>(context: context, builder: (_) => _MobileSearchDialog(session: session));
    if (query == null || query.trim().isEmpty) return;
    app.search(query);
  }
}

class _MobileDrawer extends StatelessWidget {
  const _MobileDrawer({required this.app, required this.session});

  final AppState app;
  final AgentSession session;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.l;
    final status = session.status;
    return Drawer(
      backgroundColor: t.panel,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 10),
              child: Row(
                children: [
                  const BrandMark(height: 24),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(session.agent.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.titleMedium),
                  ),
                ],
              ),
            ),
            Divider(color: t.line),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: 8),
                children: [
                  for (final (page, icon, label) in navItems(l))
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
                      child: Material(
                        color: app.section == page ? t.selected : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () {
                            Navigator.of(context).pop();
                            app.go(page);
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            child: Row(
                              children: [
                                Icon(icon, size: 20, color: app.section == page ? t.text : t.muted),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    label,
                                    style: TextStyle(
                                      color: app.section == page ? t.text : t.muted,
                                      fontWeight: app.section == page ? FontWeight.w600 : FontWeight.w400,
                                    ),
                                  ),
                                ),
                                if (page == AppPage.home && session.pendingCount > 0) _Badge(count: session.pendingCount),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Divider(color: t.line),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(session.agent.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                  if (session.agent.owner != null)
                    Text(l.assistantOf(session.agent.owner!), style: TextStyle(fontSize: 12, color: t.muted)),
                  if (status != null) Text([status.version, ?status.model].join(' · '), style: context.mono),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MobileSearchDialog extends StatefulWidget {
  const _MobileSearchDialog({required this.session});

  final AgentSession session;

  @override
  State<_MobileSearchDialog> createState() => _MobileSearchDialogState();
}

class _MobileSearchDialogState extends State<_MobileSearchDialog> {
  final controller = TextEditingController();

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    return AlertDialog(
      title: Text(l.search),
      content: SizedBox(
        width: 360,
        child: TextField(
          controller: controller,
          autofocus: true,
          textInputAction: TextInputAction.search,
          onSubmitted: (v) => Navigator.of(context).pop(v),
          decoration: InputDecoration(hintText: l.searchIn(widget.session.agent.name)),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(l.cancel)),
        FilledButton(onPressed: () => Navigator.of(context).pop(controller.text), child: Text(l.search)),
      ],
    );
  }
}

class TopBar extends StatefulWidget {
  const TopBar({super.key, required this.app, required this.session});

  final AppState app;
  final AgentSession session;

  @override
  State<TopBar> createState() => _TopBarState();
}

class _TopBarState extends State<TopBar> {
  final search = TextEditingController();

  @override
  void didUpdateWidget(TopBar old) {
    super.didUpdateWidget(old);
    // Leaving the search (another page, another famulus) empties the field.
    if (widget.app.query.isEmpty && search.text.isNotEmpty) search.clear();
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final session = widget.session;
    final t = context.tokens;
    final l = context.l;
    final elsewhere = app.pendingElsewhere;
    final window = app.window;
    final custom = window.customTitleBar;
    final controls = window.topBarControls();
    final bar = Padding(
      padding: EdgeInsets.only(left: 16, right: custom ? 6 : 16),
      child: Row(
        children: [
          // The mark keeps a quarter of its height clear on every side.
          const BrandMark(height: 24),
          const SizedBox(width: 16),
          AgentMenu(app: app, session: session),
          if (elsewhere > 0) ...[
            const SizedBox(width: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(border: Border.all(color: t.line), borderRadius: BorderRadius.circular(999)),
              child: Text(l.toDecideElsewhere(elsewhere), style: Theme.of(context).textTheme.bodySmall),
            ),
          ],
          const Spacer(),
          SizedBox(
            width: 360,
            height: 34,
            child: TextField(
              controller: search,
              onSubmitted: app.search,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                prefixIcon: Icon(Icons.search, size: 18, color: t.muted),
                prefixIconConstraints: const BoxConstraints(minWidth: 34),
                hintText: l.searchIn(session.agent.name),
                fillColor: t.bg,
              ),
            ),
          ),
          const Spacer(),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              NotificationsBell(app: app, session: session),
              SettingsMenu(app: app),
              if (controls.isNotEmpty) ...[
                const SizedBox(width: 4),
                ...controls,
              ],
            ],
          ),
        ],
      ),
    );
    return Container(
      height: 52,
      decoration: BoxDecoration(color: t.panel, border: Border(bottom: BorderSide(color: t.line))),
      child: window.wrapTopBar(bar),
    );
  }
}

class NotificationsBell extends StatefulWidget {
  const NotificationsBell({super.key, required this.app, required this.session});

  final AppState app;
  final AgentSession session;

  @override
  State<NotificationsBell> createState() => _NotificationsBellState();
}

class _NotificationsBellState extends State<NotificationsBell> {
  final menu = MenuController();

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.l;
    final session = widget.session;
    return MenuAnchor(
      controller: menu,
      alignmentOffset: const Offset(-380, 6),
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(t.panel),
        surfaceTintColor: WidgetStatePropertyAll(Colors.transparent),
        elevation: WidgetStatePropertyAll(6),
        padding: WidgetStatePropertyAll(EdgeInsets.zero),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: t.line)),
        ),
      ),
      menuChildren: [NotificationsMenu(session: session, onClose: menu.close)],
      builder: (context, controller, child) => IconButton(
        key: const Key('notifications-bell'),
        tooltip: l.navNotifications,
        onPressed: () => controller.isOpen ? controller.close() : controller.open(),
        icon: Stack(
          clipBehavior: Clip.none,
          children: [
            Icon(Icons.notifications_none, size: 21, color: session.unread > 0 ? t.text : t.muted),
            if (session.unread > 0)
              Positioned(
                right: -6,
                top: -4,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  decoration: BoxDecoration(color: t.text, borderRadius: BorderRadius.circular(9)),
                  child: Text(
                    session.unread > 99 ? '99+' : '${session.unread}',
                    style: TextStyle(color: t.bg, fontSize: 10, fontWeight: FontWeight.w700, height: 1.5),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class SettingsMenu extends StatelessWidget {
  const SettingsMenu({super.key, required this.app});

  final AppState app;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.l;
    return PopupMenuButton<String>(
      key: const Key('settings-menu'),
      tooltip: l.navSettings,
      offset: const Offset(0, 40),
      onSelected: (choice) => app.go(switch (choice) {
        'modules' => AppPage.modules,
        'about' => AppPage.about,
        'logs' => AppPage.logs,
        _ => AppPage.settings,
      }),
      itemBuilder: (context) => [
        PopupMenuItem<String>(
          value: 'general',
          child: Row(children: [Icon(Icons.tune, size: 18, color: t.muted), const SizedBox(width: 10), Text(l.settingsGeneral)]),
        ),
        PopupMenuItem<String>(
          value: 'modules',
          child: Row(children: [Icon(Icons.extension_outlined, size: 18, color: t.muted), const SizedBox(width: 10), Text(l.settingsModules)]),
        ),
        PopupMenuItem<String>(
          value: 'about',
          child: Row(children: [Icon(Icons.info_outline, size: 18, color: t.muted), const SizedBox(width: 10), Text(l.settingsAbout)]),
        ),
        const PopupMenuDivider(),
        PopupMenuItem<String>(
          value: 'logs',
          child: Row(children: [Icon(Icons.terminal, size: 18, color: t.muted), const SizedBox(width: 10), Text(l.navLogs)]),
        ),
      ],
      icon: Icon(
        Icons.settings_outlined,
        size: 21,
        color: const {AppPage.settings, AppPage.modules, AppPage.about, AppPage.logs}.contains(app.section) ? t.text : t.muted,
      ),
    );
  }
}

class AgentMenu extends StatelessWidget {
  const AgentMenu({super.key, required this.app, required this.session});

  final AppState app;
  final AgentSession session;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.l;
    return PopupMenuButton<String>(
      tooltip: l.famuliMenu,
      offset: const Offset(0, 40),
      onSelected: (id) => id == '+' ? showAddFamulus(context) : app.select(id),
      itemBuilder: (context) => [
        for (final s in app.sessions)
          PopupMenuItem<String>(
            value: s.agent.id,
            child: SizedBox(
              width: 320,
              child: Row(
                children: [
                  AgentInitial(name: s.agent.name, current: s == session),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(s.agent.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                        Text([if (s.agent.owner != null) s.agent.owner!, s.agent.host].join(' · '),
                            style: TextStyle(fontSize: 12, color: t.muted)),
                      ],
                    ),
                  ),
                  if (s.pendingCount > 0) Text(l.toDecideCount(s.pendingCount), style: TextStyle(fontSize: 12, color: t.muted)),
                  IconButton(
                    key: ValueKey('remove-famulus-${s.agent.id}'),
                    tooltip: l.remove,
                    icon: Icon(Icons.delete_outline, size: 18, color: t.muted),
                    onPressed: () {
                      Navigator.of(context).pop();
                      app.removeAgent(s.agent.id);
                    },
                  ),
                ],
              ),
            ),
          ),
        const PopupMenuDivider(),
        PopupMenuItem<String>(
          value: '+',
          child: Row(children: [Icon(Icons.add, size: 18, color: t.muted), const SizedBox(width: 10), Text(l.addFamulus)]),
        ),
      ],
      child: Container(
        padding: const EdgeInsets.fromLTRB(5, 4, 8, 4),
        decoration: BoxDecoration(color: t.bg, border: Border.all(color: t.line), borderRadius: BorderRadius.circular(8)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AgentInitial(name: session.agent.name, current: true, size: 26),
            const SizedBox(width: 8),
            Text(session.agent.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
            const SizedBox(width: 4),
            Icon(Icons.expand_more, size: 18, color: t.muted),
          ],
        ),
      ),
    );
  }
}

/// An agent is its initial on ink or paper; the one in view has a leaf-green ring.
class AgentInitial extends StatelessWidget {
  const AgentInitial({super.key, required this.name, this.current = false, this.size = 30});

  final String name;
  final bool current;
  final double size;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: t.panel2,
        borderRadius: BorderRadius.circular(size / 4),
        border: Border.all(color: current ? t.leaf : t.line, width: 2),
      ),
      child: Text(name.isEmpty ? '?' : name.characters.first.toUpperCase(), style: const TextStyle(fontWeight: FontWeight.w700)),
    );
  }
}

class Sidebar extends StatelessWidget {
  const Sidebar({super.key, required this.app, required this.session});

  final AppState app;
  final AgentSession session;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.l;
    final status = session.status;
    return Container(
      width: 208,
      padding: const EdgeInsets.fromLTRB(10, 14, 10, 12),
      decoration: BoxDecoration(color: t.panel, border: Border(right: BorderSide(color: t.line))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (page, icon, label) in navItems(l))
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Material(
                color: app.section == page ? t.selected : Colors.transparent,
                borderRadius: BorderRadius.circular(8),
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => app.go(page),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    child: Row(
                      children: [
                        Icon(icon, size: 18, color: app.section == page ? t.text : t.muted),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(label,
                              style: TextStyle(
                                color: app.section == page ? t.text : t.muted,
                                fontWeight: app.section == page ? FontWeight.w600 : FontWeight.w400,
                              )),
                        ),
                        if (page == AppPage.home && session.pendingCount > 0) _Badge(count: session.pendingCount),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          const Spacer(),
          Divider(color: t.line),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(session.agent.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                if (session.agent.owner != null)
                  Text(l.assistantOf(session.agent.owner!), style: TextStyle(fontSize: 12, color: t.muted)),
                if (status != null) Text([status.version, ?status.model].join(' · '), style: context.mono),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(color: t.text, borderRadius: BorderRadius.circular(9)),
      child: Text('$count', style: TextStyle(color: t.bg, fontSize: 11, fontWeight: FontWeight.w700, height: 1.6)),
    );
  }
}

class Welcome extends StatelessWidget {
  const Welcome({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            const BrandLockup(width: 220, stacked: true),
            const SizedBox(height: 36),
            Text(l.welcomeTitle, textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 8),
            Text(l.welcomeLede, textAlign: TextAlign.center, style: TextStyle(color: context.tokens.muted)),
            const SizedBox(height: 24),
            FilledButton(onPressed: () => showAddFamulus(context), child: Text(l.addFamulus)),
          ],
        ),
      ),
    );
  }
}
