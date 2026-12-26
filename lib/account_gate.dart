import 'cuemap_theme.dart';
import 'cuemap_design.dart';
import 'app_info.dart';
import 'account_status_dialog.dart';
import 'home_dashboard.dart';
import 'service_flow.dart';
export 'cuemap_theme.dart' show portalTheme;

import 'dart:async';

import 'team_workspace.dart';
import 'shared_library.dart';
import 'setlists.dart';
import 'scheduling.dart';

import 'package:flutter/material.dart';

import 'cue_dialogs.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final db = Supabase.instance.client;

class AccountGate extends StatefulWidget {
  final Widget Function(String userId, VoidCallback signOut) workspace;
  const AccountGate({super.key, required this.workspace});
  @override
  State<AccountGate> createState() => _AccountGateState();
}

class _AccountGateState extends State<AccountGate> {
  late StreamSubscription<AuthState> sub;
  Map<String, dynamic>? profile;
  String? error;
  bool loading = true;
  int generation = 0;
  @override
  void initState() {
    super.initState();
    sub = db.auth.onAuthStateChange.listen((_) => refresh());
    refresh();
  }

  @override
  void dispose() {
    sub.cancel();
    super.dispose();
  }

  Future<void> refresh() async {
    final g = ++generation;
    if (!mounted) return;
    setState(() {
      loading = true;
      error = null;
      profile = null;
    });
    try {
      final user = db.auth.currentUser;
      final p = user == null
          ? null
          : await db.from('profiles').select().eq('id', user.id).single();
      if (mounted && g == generation)
        setState(() {
          profile = p;
          loading = false;
        });
    } catch (e) {
      if (mounted && g == generation)
        setState(() {
          error = '$e';
          loading = false;
        });
    }
  }

  void logout() async {
    try {
      await db.auth.signOut();
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!loading && error == null && profile?['status'] == 'approved') {
      return Portal(
        key: ValueKey(profile!['id']),
        profile: profile!,
        logout: logout,
        workspace: widget.workspace,
      );
    }
    return MaterialApp(
      title: cueMapAppName,
      debugShowCheckedModeBanner: false,
      theme: portalTheme(),
      darkTheme: portalTheme(Brightness.dark),
      home: Scaffold(
        body: Center(
          child: loading
              ? const CueMapLoading(label: 'Preparing your account…', size: 104)
              : error != null
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(error!),
                    TextButton(onPressed: refresh, child: const Text('Retry')),
                    TextButton(
                      onPressed: logout,
                      child: const Text('Sign out'),
                    ),
                  ],
                )
              : db.auth.currentUser == null
              ? const Login()
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.hourglass_top, size: 48),
                    Text('Account status: ${profile?['status'] ?? 'unknown'}'),
                    const Text(
                      'Contact your administrator if you need assistance.',
                    ),
                    FilledButton(
                      onPressed: refresh,
                      child: const Text('Check status'),
                    ),
                    TextButton(
                      onPressed: logout,
                      child: const Text('Sign out'),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class Login extends StatefulWidget {
  const Login({super.key});
  @override
  State<Login> createState() => _LoginState();
}

class _LoginState extends State<Login> {
  final username = TextEditingController(),
      display = TextEditingController(),
      password = TextEditingController();
  bool register = false, busy = false;
  String? error;
  @override
  void dispose() {
    username.dispose();
    display.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    final u = username.text.trim().toLowerCase();
    if (!RegExp(r'^[a-z0-9_]{3,32}$').hasMatch(u) ||
        password.text.length < 8 ||
        (register &&
            (display.text.trim().isEmpty || display.text.trim().length > 80))) {
      setState(
        () => error = 'Enter a valid username, display name (for registration), and password of at least 8 characters.',
      );
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final email = '$u@accounts.cuemap.invalid';
      if (register) {
        await db.auth.signUp(
          email: email,
          password: password.text,
          data: {'username': u, 'display_name': display.text.trim()},
        );
      } else {
        await db.auth.signInWithPassword(email: email, password: password.text);
      }
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.all(24),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 440),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Center(child: CueWaveLogo(size: 80)),
              const SizedBox(height: 12),
              const CueMapWordmark(
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 36, fontWeight: FontWeight.bold),
              ),
              const Text(
                'Your worship team workspace',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 28),
              Text(
                register ? 'Create account' : 'Welcome back',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 16),
              TextField(
                controller: username,
                decoration: const InputDecoration(labelText: 'Username'),
              ),
              if (register) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: display,
                  decoration: const InputDecoration(labelText: 'Display name'),
                ),
              ],
              const SizedBox(height: 12),
              TextField(
                controller: password,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Password'),
                onSubmitted: (_) {
                  if (!busy) submit();
                },
              ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(
                    error!,
                    style: TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
                ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: busy ? null : submit,
                child: Text(
                  busy
                      ? 'Please wait…'
                      : register
                      ? 'Request account'
                      : 'Sign in',
                ),
              ),
              TextButton(
                onPressed: busy
                    ? null
                    : () => setState(() {
                        register = !register;
                        error = null;
                      }),
                child: Text(
                  register
                      ? 'Already have an account? Sign in'
                      : 'Create an account',
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Push personal tools onto the existing portal navigator; shared by the
/// dashboard entry points and navigation regression tests.
Future<void> openPersonalRoadmapsRoute(
  BuildContext context,
  Widget Function(VoidCallback onBack) workspace,
) async {
  await Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      settings: const RouteSettings(name: '/personal-roadmaps'),
      builder: (routeContext) => workspace(() {
        if (routeContext.mounted &&
            ModalRoute.of(routeContext)?.isCurrent == true) {
          Navigator.of(routeContext).pop();
        }
      }),
    ),
  );
}

class Portal extends StatefulWidget {
  final Map<String, dynamic> profile;
  final VoidCallback logout;
  final Widget Function(String, VoidCallback) workspace;
  const Portal({
    super.key,
    required this.profile,
    required this.logout,
    required this.workspace,
  });
  @override
  State<Portal> createState() => _PortalState();
}

class _PortalState extends State<Portal> {
  bool _personalOpening = false;
  bool _desktopNavigating = false;
  bool? _sidebarCompact;
  final _navigatorKey = GlobalKey<NavigatorState>();
  late final WorkspaceRouteTracker _routes = WorkspaceRouteTracker(onChanged: () {
    // Navigator can report its initial route during build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  });
  int page = 0;
  ThemeMode mode = ThemeMode.system;
  // Keep the approved-session MaterialApp and navigator mounted. Personal
  // roadmaps are a normal route, not a second app replacing the dashboard.
  Future<void> _openPersonalWorkspace(BuildContext context) async {
    if (_personalOpening || !mounted) return;
    setState(() => _personalOpening = true);
    try {
      await openPersonalRoadmapsRoute(
        context,
        (back) => widget.workspace(widget.profile['id'] as String, back),
      );
    } finally {
      if (mounted) setState(() => _personalOpening = false);
    }
  }

  Future<void> _selectDesktop(int index) async {
    if (_desktopNavigating || !mounted) return;
    final navigator = _navigatorKey.currentState;
    if (navigator == null || _routes.top is PopupRoute<dynamic>) return;
    if (index == 5 && _personalOpening) return;
    _desktopNavigating = true;
    try {
      if (!await _routes.returnToRoot(navigator) || !mounted) return;
      if (index == 5) {
        // Do not keep the select lock while the personal route is open.
        unawaited(_openPersonalWorkspace(navigator.context));
      } else {
        setState(() => page = index == 4 ? 5 : index == 6 ? 4 : index);
      }
    } finally {
      _desktopNavigating = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final owner = widget.profile['is_owner'] == true;
    final name = '${widget.profile['display_name'] ?? 'Account'}';
    const destinations = [
      WorkspaceDestination('Home', Icons.home_outlined),
      WorkspaceDestination('Services', Icons.event_outlined),
      WorkspaceDestination('Songs', Icons.library_music_outlined),
      WorkspaceDestination('Teams', Icons.groups_outlined),
      WorkspaceDestination('More', Icons.settings_outlined),
    ];
    const mobileDestinations = [
      WorkspaceDestination('Home', Icons.home_outlined),
      WorkspaceDestination('Services', Icons.event_outlined),
      WorkspaceDestination('Songs', Icons.library_music_outlined),
      WorkspaceDestination('Live', Icons.sensors),
      WorkspaceDestination('More', Icons.more_horiz),
    ];
    final sections = [
      ...destinations.take(4),
      const WorkspaceDestination('Settings & tools', Icons.settings_outlined),
      const WorkspaceDestination('Live worship', Icons.sensors),
    ];
    final desktopDestinations = [
      ...destinations.take(4),
      const WorkspaceDestination('Live worship', Icons.sensors),
      const WorkspaceDestination('Personal', Icons.edit_note),
      const WorkspaceDestination('Settings', Icons.settings_outlined),
    ];
    void select(int value) => setState(() => page = value);
    return MaterialApp(
      title: cueMapAppName,
      debugShowCheckedModeBanner: false,
      theme: portalTheme(),
      darkTheme: portalTheme(Brightness.dark),
      themeMode: mode,
      navigatorKey: _navigatorKey,
      navigatorObservers: [_routes],
      builder: (context, child) => WorkspaceShell(
        sidebar: (width) {
          final top = _routes.top;
          return Stack(children: [
            WorkspaceSidebar(
              title: cueMapAppName,
              width: width,
              compact: _sidebarCompact ?? workspaceCompactRail(width),
              onCompactChanged: (value) => setState(() => _sidebarCompact = value),
              destinations: desktopDestinations,
              bottomDestinationIndex: desktopDestinations.length - 1,
              selectedIndex: _personalOpening ? 5
                  : const ['/about', '/share', '/account-settings', '/owner-studio'].contains(top?.settings.name) ? 6
                  : page == 5 ? 4 : page == 4 ? 6 : page,
              onSelected: (index) => unawaited(_selectDesktop(index)),
            ),
            // Dialog routes live in the content Navigator. Continue their
            // barrier over the persistent sidebar without hiding the logo.
            if (top is RawDialogRoute<dynamic>)
              Positioned.fill(child: AbsorbPointer(
                child: ColoredBox(color: top.barrierColor ?? Colors.transparent),
              )),
          ]);
        },
        child: child ?? const SizedBox.shrink(),
      ),
      home: Builder(builder: (context) {
        final desktop = WorkspaceShellScope.hasDesktopSidebar(context);
        Future<void> openSettings() async {
          await Navigator.of(context).push(MaterialPageRoute(
            settings: const RouteSettings(name: '/account-settings'),
            builder: (_) => Scaffold(
              appBar: AppBar(title: const Text('Settings')),
              body: AccountSettings(profile: widget.profile),
            ),
          ));
          if (mounted) setState(() {});
        }
        final content = page == 4
            ? WorkspacePage(maxWidth: 1050, children: [
                const WorkspaceHeading('Settings & tools', large: true,
                  subtitle: 'Manage your account, appearance and personal library.'),
                const SizedBox(height: 24),
                const WorkspaceHeading('Account'),
                const SizedBox(height: 10),
                WorkspacePanel(
                  padding: const EdgeInsets.all(4),
                  child: Column(children: [
                    WorkspaceAction(icon: Icons.person_outline, title: 'Account settings',
                      subtitle: '${widget.profile['display_name'] ?? 'Account'}${owner ? ' · Owner' : ''}', onTap: openSettings),
                    const Divider(height: 1, indent: 14, endIndent: 14),
                    ListTile(
                      leading: const WorkspaceGlyph(Icons.contrast),
                      title: const Text('Appearance'),
                      subtitle: const Text('Choose your theme'),
                      trailing: DropdownButton<ThemeMode>(
                        value: mode,
                        underline: const SizedBox.shrink(),
                        onChanged: (value) { if (value != null) setState(() => mode = value); },
                        items: const [
                          DropdownMenuItem(value: ThemeMode.system, child: Text('System')),
                          DropdownMenuItem(value: ThemeMode.light, child: Text('Light')),
                          DropdownMenuItem(value: ThemeMode.dark, child: Text('Dark')),
                        ],
                      ),
                    ),
                  ]),
                ),
                const SizedBox(height: 24),
                const WorkspaceHeading('Workspace'),
                const SizedBox(height: 10),
                WorkspacePanel(padding: const EdgeInsets.all(4), child: Column(children: [
                  if (!desktop) ...[
                    WorkspaceAction(icon: Icons.groups_outlined, title: 'Worship teams',
                      subtitle: 'Team members and administration', onTap: () => select(3)),
                    const Divider(height: 1, indent: 14, endIndent: 14),
                  ],
                  WorkspaceAction(icon: Icons.sensors, title: 'Live worship',
                    subtitle: 'Choose a service for live performance', onTap: () => select(5)),
                  const Divider(height: 1, indent: 14, endIndent: 14),
                  WorkspaceAction(icon: Icons.edit_note, title: 'Personal roadmaps',
                    subtitle: 'Your device-only song library and settings',
                    onTap: () => _openPersonalWorkspace(context)),
                  if (owner) ...[
                    const Divider(height: 1, indent: 14, endIndent: 14),
                    WorkspaceAction(
                      icon: Icons.admin_panel_settings_outlined,
                      title: 'Owner Studio', subtitle: 'Manage platform accounts and approvals',
                      onTap: () => Navigator.of(context).push(MaterialPageRoute(
                        settings: const RouteSettings(name: '/owner-studio'),
                        builder: (_) => Scaffold(
                          appBar: AppBar(title: const Text('Owner Studio')),
                          body: const OwnerStudio(),
                        ),
                      )),
                    ),
                  ],
                ])),
                const SizedBox(height: 24),
                const WorkspaceHeading('Help & information'),
                const SizedBox(height: 10),
                WorkspacePanel(padding: const EdgeInsets.all(4), child: Column(children: [
                  WorkspaceAction(icon: Icons.share_outlined, title: 'Share $cueMapAppName',
                    subtitle: 'Share the app with your friends and team',
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(settings: const RouteSettings(name: '/share'), builder: (_) => const ShareCueMapPage()))),
                  const Divider(height: 1, indent: 14, endIndent: 14),
                  WorkspaceAction(icon: Icons.info_outline, title: 'About $cueMapAppName',
                    subtitle: 'App information, version and copyright',
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(settings: const RouteSettings(name: '/about'), builder: (_) => const AboutCueMapPage()))),
                ])),
              ])
            : Teams(
                key: ValueKey(page),
                profile: widget.profile,
                section: page,
                openLocal: () => _openPersonalWorkspace(context),
                onNavigate: select,
              );
        return Scaffold(
              key: const ValueKey('portal-main'),
              appBar: WorkspaceTopBar(
                title: sections[page].label,
                sectionIcon: sections[page].icon,
                appName: cueMapAppName,
                desktop: desktop,
                accountName: name,
                isOwner: owner,
                mode: mode,
                onAppearanceChanged: (value) => setState(() => mode = value),
                onAccountSettings: openSettings,
                onSignOut: widget.logout,
                onShare: () => Navigator.of(context).push(MaterialPageRoute(
                  settings: const RouteSettings(name: '/share'),
                  builder: (_) => const ShareCueMapPage(),
                )),
              ),
              body: content,
              bottomNavigationBar: desktop ? null : WorkspaceBottomNav(
                destinations: mobileDestinations,
                selectedIndex: mobileNavigationIndex(page),
                onSelected: (index) => select(mobileNavigationPage(index))),
            );
      }),
    );
  }
}

class Teams extends StatefulWidget {
  final VoidCallback openLocal;
  final int section;
  final ValueChanged<int>? onNavigate;
  final Map<String, dynamic> profile;
  const Teams({
    super.key,
    required this.openLocal,
    required this.profile,
    this.section = 0,
    this.onNavigate,
  });
  @override
  State<Teams> createState() => _TeamsState();
}

class _TeamsState extends State<Teams> {
  late Future<Map<String, dynamic>> data;
  Future<Map<String, dynamic>> load() async {
    final teams = await db.from('teams').select().order('name');
    final members = await db
        .from('members')
        .select('team_id,permission')
        .eq('user_id', widget.profile['id']);
    final now = DateTime.now();
    final today =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final services = await db
        .from('setlists')
        .select('id,name,service_date,team_id,song_ids')
        .gte('service_date', today)
        .order('service_date', ascending: true);

    return {'teams': teams, 'members': members, 'services': services};
  }

  @override
  void initState() {
    super.initState();
    data = load();
  }

  void refresh() {
    if (mounted)
      setState(() {
        data = load();
      });
  }

  Future<void> create() async {
    final c = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => CueDialog(
        title: const Text('Create worship team'), icon: Icons.group_add_outlined,
        content: TextField(
          controller: c,
          decoration: const InputDecoration(labelText: 'Team name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, c.text.trim()),
            child: const Text('Create'),
          ),
        ],
      ),
    );
    c.dispose();
    if (name == null || name.isEmpty) return;
    try {
      await db.rpc('create_team', params: {'team_name': name});
      refresh();
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> go(Widget child) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => child));
    refresh();
  }

  bool administrator(Map t, List members) =>
      widget.profile['is_owner'] == true ||
      members.any((m) => m['team_id'] == t['id'] && m['permission'] == 'admin');

  Future<void> newService(List teams, List members) async {
    final available = teams.where((t) => editable(t as Map, members)).toList();
    if (available.isEmpty) return;
    final Map? t = available.length == 1 ? available.first as Map
      : await showDialog<Map>(context: context, builder: (ctx) => CueChoiceDialog(
        title: const Text('Choose a team'), icon: Icons.groups_outlined,
        children: [
          for (final team in available)
            CueChoiceTile(onTap: () => Navigator.pop(ctx, team), title: '${team['name']}', icon: Icons.groups_outlined),
        ],
      ));
    if (t == null || !mounted) return;
    await createTeamService(context, t['id'].toString());
    refresh();
  }

  bool editable(Map t, List members) =>
      widget.profile['is_owner'] == true ||
      members.any(
        (m) =>
            m['team_id'] == t['id'] &&
            ['admin', 'editor'].contains(m['permission']),
      );
  Future<void> choose(List teams, List members, bool sets, {bool calendar = false}) async {
    if (teams.isEmpty) {
      await create();
      return;
    }
    final Map? t = teams.length == 1
        ? teams.first as Map
        : await showDialog<Map>(
            context: context,
            builder: (ctx) => CueChoiceDialog(
              title: const Text('Choose worship team'), icon: Icons.groups_outlined,
              children: [
                for (final team in teams)
                  CueChoiceTile(
                    onTap: () => Navigator.pop(ctx, team), title: '${team['name']}', icon: Icons.groups_outlined,
                  ),
              ],
            ),
          );
    if (t == null || !mounted) return;
    await go(
      sets
          ? TeamSetlists(
              teamId: t['id'].toString(),
              editable: editable(t, members),
              initialCalendar: calendar,
            )
          : SharedLibrary(
              teamId: t['id'].toString(),
              editable: editable(t, members),
            ),
    );
  }

  Future<void> chooseScheduling(List teams,{bool inbox=false, bool personal=false}) async {
    if (teams.isEmpty) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Join or create a worship team first.')),
      );
      return;
    }
    final Map? team = teams.length == 1
        ? teams.first as Map
        : await showDialog<Map>(
            context: context,
            builder: (ctx) => CueChoiceDialog(
              title: const Text('Choose worship team'), icon: Icons.groups_outlined,
              children: [
                for (final t in teams)
                  CueChoiceTile(
                    onTap: () => Navigator.pop(ctx, t), title: '${t['name']}', icon: Icons.groups_outlined,
                  ),
              ],
            ),
          );
    if (team != null && mounted) {
      await go(TeamSchedulingPage(teamId: team['id'].toString(),openInbox:inbox,personalSchedule:personal));
    }
  }

  Map? findTeam(List teams, dynamic id) {
    for (final t in teams) {
      if (t['id'] == id) return t as Map;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final local = MaterialLocalizations.of(context);
    return FutureBuilder<Map<String, dynamic>>(
      future: data,
      builder: (context, snapshot) {
        final d = snapshot.data;
        if (d == null) {
          if (snapshot.hasError) {
            return WorkspacePage(children: [
              WorkspacePanel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const WorkspaceHeading('Could not load your workspace',
                  subtitle: 'Check your connection and try again.'),
                const SizedBox(height: 10),
                Text('${snapshot.error}', style: theme.textTheme.bodySmall),
                const SizedBox(height: 12),
                FilledButton.icon(onPressed: refresh, icon: const Icon(Icons.refresh), label: const Text('Try again')),
                TextButton(onPressed: widget.openLocal, child: const Text('Open personal roadmaps')),
              ])),
            ]);
          }
          return const CueMapLoading();
        }
        final teams = d['teams'] as List;
        final members = d['members'] as List;
        final services = d['services'] as List;

        String teamName(Map service) => '${findTeam(teams, service['team_id'])?['name'] ?? 'Worship team'}';
        int songs(Map service) => (service['song_ids'] as List?)?.length ?? 0;
        String songCount(Map service) => '${songs(service)} ${songs(service) == 1 ? 'song' : 'songs'}';
        Future<void> openService(Map service) async {
          final t = findTeam(teams, service['team_id']);
          if (t == null) return;
          await openTeamService(context, t['id'].toString(), service['id'].toString(), editable(t, members));
          refresh();
        }
        Widget serviceRow(Map service) {
          final date = DateTime.tryParse('${service['service_date']}');
          return ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            leading: Container(
              width: 46, height: 48,
              decoration: BoxDecoration(color: colors.primaryContainer, borderRadius: BorderRadius.circular(8)),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Text(date == null ? '—' : '${date.day}', style: theme.textTheme.titleLarge?.copyWith(color: colors.onPrimaryContainer)),
                Text(date == null ? '' : const ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'][date.month - 1],
                  maxLines: 1, style: theme.textTheme.labelSmall?.copyWith(color: colors.onPrimaryContainer)),
              ]),
            ),
            title: Text('${service['name']}', style: theme.textTheme.titleMedium, maxLines: 2, overflow: TextOverflow.ellipsis),
            subtitle: Text('${teamName(service)} · ${songCount(service)}${date == null ? '' : '\n${local.formatFullDate(date)}'}'),
            trailing: const Icon(Icons.chevron_right, size: 20),
            onTap: findTeam(teams, service['team_id']) == null ? null : () => openService(service),
          );
        }
        Widget nextService(Map service) {
          final date = DateTime.tryParse('${service['service_date']}');
          final t = findTeam(teams, service['team_id']);
          final now = DateTime.now();
          final days = date == null ? null : DateTime.utc(date.year, date.month, date.day)
              .difference(DateTime.utc(now.year, now.month, now.day)).inDays;
          final timing = days == null ? 'Date unavailable' : days == 0 ? 'Today'
              : days == 1 ? 'Tomorrow' : 'In $days days';
          return WorkspacePanel(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: Text('Next service', style: theme.textTheme.labelLarge?.copyWith(color: colors.primary))),
              Text(timing, style: theme.textTheme.labelLarge?.copyWith(color: colors.onSurfaceVariant)),
            ]),
            const SizedBox(height: 16),
            Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
              Container(width: 60, height: 68, alignment: Alignment.center,
                decoration: BoxDecoration(color: colors.primaryContainer, borderRadius: BorderRadius.circular(10)),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text(date == null ? '—' : const ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'][date.month - 1].toUpperCase(),
                    style: theme.textTheme.labelSmall?.copyWith(color: colors.onPrimaryContainer)),
                  Text(date == null ? '—' : '${date.day}', style: theme.textTheme.headlineMedium?.copyWith(color: colors.onPrimaryContainer)),
                ]),
              ),
              const SizedBox(width: 16),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${service['name']}', style: theme.textTheme.headlineSmall, maxLines: 3, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 5),
                Text(teamName(service), style: theme.textTheme.titleMedium),
                const SizedBox(height: 4),
                Text(date == null ? 'Date unavailable' : local.formatFullDate(date),
                  style: theme.textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant)),
              ])),
            ]),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: colors.surfaceContainerHighest, borderRadius: BorderRadius.circular(8)),
              child: Row(children: [
                Icon(Icons.library_music_outlined, color: colors.primary),
                const SizedBox(width: 10),
                Expanded(child: Text(songs(service) == 0
                    ? 'No songs have been added to this service.'
                    : '${songCount(service)} in the planned setlist.',
                    style: theme.textTheme.bodyMedium)),
              ]),
            ),
            const Divider(height: 20),
            Wrap(spacing: 10, runSpacing: 8, children: [
              FilledButton.icon(onPressed: t == null ? null : () => openService(service),
                icon: const Icon(Icons.arrow_forward, size: 18), label: const Text('Open service')),
              OutlinedButton.icon(onPressed: t == null ? null : () => go(ServiceSchedulingPage(
                teamId: t['id'].toString(), serviceId: service['id'].toString())),
                icon: const Icon(Icons.groups_outlined, size: 18), label: const Text('Team schedule')),
              OutlinedButton.icon(onPressed: t == null ? null : () => go(ServiceFlowPage(
                teamId: t['id'].toString(), serviceId: service['id'].toString(), editable: editable(t, members))),
                icon: const Icon(Icons.view_agenda_outlined, size: 18), label: const Text('Service flow')),
            ]),
          ]));
        }

        Widget group(List<Widget> rows) => WorkspacePanel(
          padding: const EdgeInsets.all(4),
          child: Column(children: [
            for (var i = 0; i < rows.length; i++) ...[
              if (i > 0) const Divider(height: 1, indent: 14, endIndent: 14),
              rows[i],
            ],
          ]),
        );
        Widget empty(IconData icon, String title, String description, Widget action) =>
          WorkspacePanel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            WorkspaceGlyph(icon), const SizedBox(height: 10),
            Text(title, style: theme.textTheme.titleMedium),
            const SizedBox(height: 5),
            Text(description, style: theme.textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant)),
            const SizedBox(height: 10), action,
          ]));
        Widget serviceList(List rows) => group([for (final r in rows) serviceRow(r as Map)]);
        Widget teamList() => teams.isEmpty
          ? empty(Icons.groups_outlined, 'No worship teams', 'Create your first team to plan services together.',
              TextButton.icon(onPressed: create, icon: const Icon(Icons.add), label: const Text('Create team')))
          : group([
              for (final t in teams)
                WorkspaceAction(
                  icon: Icons.groups_outlined,
                  title: '${t['name']}',
                  subtitle: editable(t, members) ? 'Manage songs and services' : 'View songs and services',
                  onTap: () => go(TeamWorkspace(team: Map<String, dynamic>.from(t))),
                ),
            ]);
        Widget scheduleLinks() => group([
          WorkspaceAction(icon: Icons.event_available_outlined, title: 'Team scheduling',
            subtitle: 'Calendar, assignments and service readiness', onTap: () => chooseScheduling(teams)),
          WorkspaceAction(icon: Icons.notifications_none, title: 'Scheduling inbox',
            subtitle: 'Invitations and service changes', onTap: () => chooseScheduling(teams, inbox: true)),
        ]);
        Widget noServices() => empty(Icons.event_outlined, 'No upcoming services',
          'Plan a service for your next gathering.',
          TextButton.icon(onPressed: () => choose(teams, members, true), icon: const Icon(Icons.arrow_forward), label: const Text('Open setlists')));
        final futureServices = services.skip(1).take(6).toList();
        final adminTeams = teams.where((t) => administrator(t as Map, members)).toList();
        final canCreate = teams.any((t) => editable(t as Map, members));
        final agenda = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          WorkspaceHeading('Service agenda', action: TextButton(
            onPressed: () => widget.onNavigate?.call(1),
            child: const Text('All services'))),
          const SizedBox(height: 10),
          if (futureServices.isEmpty)
            WorkspacePanel(child: Text('No additional upcoming services.', style: theme.textTheme.bodyMedium))
          else serviceList(futureServices),
        ]);
        final workspace = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          WorkspaceHeading('My worship teams', action: TextButton(
            onPressed: () => widget.onNavigate?.call(3),
            child: const Text('All teams'),
          )),
          const SizedBox(height: 10),
          if (teams.isEmpty)
            empty(Icons.groups_outlined, 'No worship teams', 'Create a team to plan together.',
              TextButton.icon(onPressed: create, icon: const Icon(Icons.add), label: const Text('New team')))
          else group([
            for (final t in teams.take(4))
              WorkspaceAction(icon: Icons.groups_outlined, title: '${t['name']}',
                subtitle: administrator(t, members) ? 'Team management' : 'Team workspace',
                onTap: () => go(TeamWorkspace(team: Map<String, dynamic>.from(t), initialPeople: administrator(t, members)))),
          ]),
        ]);
        final withoutSongs = services.where((service) => songs(service as Map) == 0).toList();
        final attention = withoutSongs.isEmpty ? null : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const WorkspaceHeading('Setlist preparation'),
          const SizedBox(height: 10),
          WorkspacePanel(padding: const EdgeInsets.all(4),
            child: WorkspaceAction(icon: Icons.playlist_add_outlined,
              title: '${withoutSongs.length} ${withoutSongs.length == 1 ? 'service' : 'services'} without songs',
              subtitle: 'Review the next unplanned setlist',
              onTap: findTeam(teams, withoutSongs.first['team_id']) == null
                  ? null : () => openService(withoutSongs.first as Map),
            )),
        ]);
        final calendarServices = <DashboardCalendarService>[];
        for (final record in services) {
          final service = record as Map;
          final date = DateTime.tryParse('${service['service_date']}');
          if (date == null) continue;
          calendarServices.add(DashboardCalendarService(
            name: '${service['name']}', team: teamName(service), date: date,
            onOpen: findTeam(teams, service['team_id']) == null ? null : () => openService(service),
          ));
        }
        final displayName = '${widget.profile['display_name'] ?? ''}'.trim();
        final firstName = displayName.isEmpty ? '' : displayName.split(RegExp(r'\s+')).first;

        if (widget.section == 0) {
          return RefreshIndicator(
            onRefresh: () async { refresh(); try { await data; } catch (_) { /* FutureBuilder displays the error. */ } },
            child: HomeDashboard(
              status: snapshot.hasError
                  ? Text('Refresh failed. Showing previously loaded data.', style: TextStyle(color: colors.error))
                  : snapshot.connectionState == ConnectionState.waiting ? const LinearProgressIndicator() : null,
              heading: WorkspaceHeading(firstName.isEmpty ? 'Your workspace' : 'Welcome back, $firstName',
                large: true, subtitle: local.formatFullDate(DateTime.now()),
                action: canCreate ? FilledButton.icon(onPressed: () => newService(teams, members),
                  icon: const Icon(Icons.add, size: 18), label: const Text('New service')) : null),
              nextService: services.isEmpty
                  ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      const WorkspaceHeading('Next service'), const SizedBox(height: 10), noServices(),
                    ])
                  : nextService(services.first as Map),
              agenda: agenda,
              attention: attention,
              calendar: DashboardCalendar(today: DateTime.now(), services: calendarServices,
                onOpenCalendar: teams.isEmpty ? null : () => choose(teams, members, true, calendar: true)),
              teams: workspace,
            ),
          );
        }
        return RefreshIndicator(
          onRefresh: () async { refresh(); try { await data; } catch (_) { /* FutureBuilder displays the error. */ } },
          child: WorkspacePage(
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              if (snapshot.connectionState == ConnectionState.waiting) const LinearProgressIndicator(),
              if (snapshot.hasError)
                Text('Refresh failed. Showing previously loaded data.', style: TextStyle(color: colors.error)),
              if (widget.section == 1) ...[
                WorkspaceHeading('Services', large: true, subtitle: '${services.length} upcoming',
                  action: Wrap(spacing: 8, runSpacing: 8, children: [
                    OutlinedButton.icon(onPressed: () => chooseScheduling(teams, personal: true),
                      icon: const Icon(Icons.person_outline, size: 18), label: const Text('My schedule')),
                    FilledButton.icon(onPressed: () => choose(teams, members, true),
                      icon: const Icon(Icons.event_note, size: 18), label: const Text('Open planner')),
                  ])),
                const SizedBox(height: 22),
                if (services.isEmpty) noServices() else serviceList(services),
                const SizedBox(height: 24),
                const WorkspaceHeading('Scheduling'), const SizedBox(height: 10), scheduleLinks(),
              ],
              if (widget.section == 2) ...[
                const WorkspaceHeading('Song libraries', large: true, subtitle: 'Open a team library or your personal arrangements.'),
                const SizedBox(height: 22),
                if (teams.isEmpty)
                  empty(Icons.library_music_outlined, 'No team libraries', 'Create a team to share arrangements.',
                    TextButton(onPressed: create, child: const Text('Create team')))
                else group([
                  for (final t in teams)
                    WorkspaceAction(icon: Icons.library_music_outlined, title: '${t['name']}',
                      subtitle: 'Shared arrangements',
                      onTap: () => go(SharedLibrary(teamId: t['id'].toString(), editable: editable(t, members)))),
                ]),
                const SizedBox(height: 16),
                group([WorkspaceAction(icon: Icons.edit_note, title: 'Personal roadmaps', subtitle: 'Private library on this device', onTap: widget.openLocal)]),
              ],
              if (widget.section == 3) ...[
                WorkspaceHeading('Worship teams', large: true, subtitle: '${teams.length} teams',
                  action: FilledButton.icon(onPressed: create, icon: const Icon(Icons.add), label: const Text('New team'))),
                const SizedBox(height: 22),
                teamList(),
                if (adminTeams.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  const WorkspaceHeading('Team management'),
                  const SizedBox(height: 10),
                  group([
                    for (final t in adminTeams)
                      WorkspaceAction(icon: Icons.admin_panel_settings_outlined, title: '${t['name']}',
                        subtitle: 'Create accounts, add members and manage access',
                        onTap: () => go(TeamWorkspace(team: Map<String, dynamic>.from(t), initialPeople: true))),
                  ]),
                ],
              ],
              if (widget.section == 5) ...[
                const WorkspaceHeading('Live worship', large: true, subtitle: 'Open a service to start or join its live session.'),
                const SizedBox(height: 22),
                if (services.isEmpty) noServices() else serviceList(services),
              ],
            ],
          ),
        );
      },
    );
  }
}

class AccountSettings extends StatefulWidget {
  final Map<String, dynamic> profile;
  const AccountSettings({super.key, required this.profile});
  @override
  State<AccountSettings> createState() => _AccountSettingsState();
}

class _AccountSettingsState extends State<AccountSettings> {
  late final TextEditingController name;
  final pass = TextEditingController();
  bool busy = false;
  @override
  void initState() {
    super.initState();
    name = TextEditingController(
      text: widget.profile['display_name'] as String,
    );
  }

  @override
  void dispose() {
    name.dispose();
    pass.dispose();
    super.dispose();
  }

  Future<void> save(bool password) async {
    setState(() => busy = true);
    try {
      if (password) {
        if (pass.text.length < 8) throw Exception('Use at least 8 characters');
        await db.auth.updateUser(UserAttributes(password: pass.text));
        pass.clear();
      } else {
        await db
            .from('profiles')
            .update({'display_name': name.text.trim()})
            .eq('id', widget.profile['id']);
        widget.profile['display_name'] = name.text.trim();
      }
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Saved')));
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => WorkspacePage(maxWidth: 850, children: [
    const WorkspaceHeading('Account settings', large: true),
    const SizedBox(height: 24),
    WorkspacePanel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const WorkspaceHeading('Profile'),
      const SizedBox(height: 15),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const WorkspaceGlyph(Icons.person_outline),
        title: Text('@${widget.profile['username']}'),
        subtitle: const Text('Username · cannot be changed'),
      ),
      const SizedBox(height: 12),
      TextField(controller: name, decoration: const InputDecoration(labelText: 'Display name')),
      const SizedBox(height: 12),
      FilledButton(onPressed: busy ? null : () => save(false), child: const Text('Save display name')),
    ])),
    const SizedBox(height: 20),
    WorkspacePanel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const WorkspaceHeading('Security', subtitle: 'Update your account password.'),
      const SizedBox(height: 16),
      TextField(controller: pass, obscureText: true, decoration: const InputDecoration(labelText: 'New password')),
      const SizedBox(height: 12),
      FilledButton(onPressed: busy ? null : () => save(true), child: const Text('Change password')),
    ])),
  ]);

}

class OwnerStudio extends StatefulWidget {
  const OwnerStudio({super.key});
  @override
  State<OwnerStudio> createState() => _OwnerStudioState();
}

class _OwnerStudioState extends State<OwnerStudio> {
  late Future<Map<String, dynamic>> data;
  bool busy = false;
  Future<Map<String, dynamic>> load() async => {
    'settings': await db.from('platform_settings').select().single(),
    'users': await db.from('profiles').select().order('username'),
  };
  @override
  void initState() {
    super.initState();
    data = load();
  }

  Future<void> action(String rpc, Map<String, dynamic> params) async {
    setState(() => busy = true);
    try {
      await db.rpc(rpc, params: params);
      if (mounted)
        setState(() {
          data = load();
        });
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>>(
    future: data,
    builder: (context, s) {
      if (s.hasError) return Center(child: Text('${s.error}'));
      if (!s.hasData) return const CueMapLoading(label: 'Loading Owner Studio…');
      final d = s.data!;
      final users = d['users'] as List;
      final pending = users.where((u) => u['status'] == 'pending').length;
      return WorkspacePage(maxWidth: 1120, children: [
          WorkspaceHeading('Owner Studio', large: true,
            subtitle: '${users.length} accounts · $pending pending'),
          const SizedBox(height: 24),
          WorkspacePanel(padding: const EdgeInsets.all(8), child: SwitchListTile(
            secondary: const WorkspaceGlyph(Icons.verified_user_outlined),
            title: const Text('Automatically approve new accounts'),
            value: d['settings']['auto_approve'] == true,
            onChanged: busy ? null : (v) => action('set_auto_approval', {'enabled': v}),
          )),
          const SizedBox(height: 24),
          const WorkspaceHeading('Account requests and users'),
          const SizedBox(height: 10),
          WorkspacePanel(padding: const EdgeInsets.all(4), child: Column(children: [
            for (var i = 0; i < users.length; i++) ...[
              if (i > 0) const Divider(height: 1, indent: 14, endIndent: 14),
              _accountRow(users[i] as Map),
            ],
          ])),
        ]);
    },
  );

  Widget _accountRow(Map u) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final owner = u['is_owner'] == true;
    final name = '${u['display_name'] ?? 'Account'}'.trim();
    final status = '${u['status']}';
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      leading: CircleAvatar(
        backgroundColor: colors.primaryContainer,
        foregroundColor: colors.onPrimaryContainer,
        child: owner ? const Icon(Icons.workspace_premium)
          : Text(name.isEmpty ? '?' : String.fromCharCode(name.runes.first).toUpperCase(),
              style: const TextStyle(fontWeight: FontWeight.w700)),
      ),
      title: Text(owner ? '$name (Owner)' : name, style: theme.textTheme.titleMedium),
      subtitle: Padding(padding: const EdgeInsets.only(top: 5), child: Wrap(
        spacing: 10, runSpacing: 5, crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text('@${u['username']}', style: theme.textTheme.bodySmall),
          AccountStatusBadge(status),
        ],
      )),
      trailing: Icon(owner ? Icons.workspace_premium_outlined : Icons.chevron_right),
      onTap: busy || owner ? null : () async {
        final v = await showDialog<String>(
          context: context,
          builder: (_) => AccountStatusDialog(
            name: name, username: '${u['username']}', currentStatus: status,
          ),
        );
        if (v == null || !mounted) return;
        final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => CueDialog(
            title: const Text('Confirm account change'),
            subtitle: name,
            icon: Icons.admin_panel_settings_outlined,
            tone: ['declined', 'suspended'].contains(v) ? CueDialogTone.danger : CueDialogTone.standard,
            content: SizedBox(width: 430, child: Column(mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(accountStatusDescription(v)),
                const SizedBox(height: 15),
                Wrap(spacing: 10, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  AccountStatusBadge(status),
                  const Icon(Icons.arrow_forward, size: 20),
                  AccountStatusBadge(v),
                ]),
              ],
            )),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Confirm')),
            ],
          ),
        );
        if (ok == true && mounted) await action('review_account', {
          'target': u['id'],
          'decision': v,
        });
      },
    );
  }
}
