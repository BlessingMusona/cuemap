import 'cuemap_theme.dart';
export 'cuemap_theme.dart' show portalTheme;

import 'dart:async';

import 'team_workspace.dart';
import 'shared_library.dart';
import 'setlists.dart';
import 'scheduling.dart';

import 'package:flutter/material.dart';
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
      debugShowCheckedModeBanner: false,
      theme: portalTheme(),
      home: Scaffold(
        body: Center(
          child: loading
              ? const CircularProgressIndicator()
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
              const Icon(
                Icons.library_music,
                size: 48,
                color: Color(0xff234d9b),
              ),
              const Text(
                'CueMap',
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
                    style: const TextStyle(color: Colors.red),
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
  int page = 0;
  ThemeMode mode = ThemeMode.system;
  // Keep the approved-session MaterialApp and navigator mounted. Personal
  // roadmaps are a normal route, not a second app replacing the dashboard.
  Future<void> _openPersonalWorkspace(BuildContext context) async {
    if (_personalOpening || !mounted) return;
    _personalOpening = true;
    try {
      await openPersonalRoadmapsRoute(
        context,
        (back) => widget.workspace(widget.profile['id'] as String, back),
      );
    } finally {
      _personalOpening = false;
      if (mounted) setState(() => page = 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final owner = widget.profile['is_owner'] == true;
    final labels = ['Home', 'Services', 'Songs', 'Teams', 'More'];
    final icons = [
      Icons.home_outlined,
      Icons.event_outlined,
      Icons.library_music_outlined,
      Icons.groups_outlined,
      Icons.settings_outlined,
    ];
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: portalTheme(),
      darkTheme: portalTheme(Brightness.dark),
      themeMode: mode,
      home: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 800;
          final content = page == 4
              ? ListView(
                  padding: const EdgeInsets.all(24),
                  children: [
                    Text(
                      'More',
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.settings_outlined),
                        title: const Text('Account settings'),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => Scaffold(
                              appBar: AppBar(title: const Text('Settings')),
                              body: AccountSettings(profile: widget.profile),
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (owner)
                      Card(
                        child: ListTile(
                          leading: const Icon(
                            Icons.admin_panel_settings_outlined,
                          ),
                          title: const Text('Owner Studio'),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => Scaffold(
                                appBar: AppBar(
                                  title: const Text('Owner Studio'),
                                ),
                                body: const OwnerStudio(),
                              ),
                            ),
                          ),
                        ),
                      ),
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.edit_note),
                        title: const Text('Personal roadmaps'),
                        subtitle: const Text('Your device-only song library and settings'),
                        onTap: () => _openPersonalWorkspace(context),
                      ),
                    ),
                  ],
                )
              : Teams(
                  key: ValueKey(page),
                  profile: widget.profile,
                  section: page,
                  openLocal: () => _openPersonalWorkspace(context),
                );
          return Scaffold(
            appBar: AppBar(
              title: const Text(
                'CueMap',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              actions: [
                if (owner)
                  const Icon(Icons.workspace_premium, color: Colors.amber),
                if (wide)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Center(
                      child: Text(
                        '${widget.profile['display_name']}${owner ? ' (Owner)' : ''}',
                      ),
                    ),
                  ),
                PopupMenuButton<ThemeMode>(
                  tooltip: 'Appearance',
                  icon: const Icon(Icons.contrast),
                  onSelected: (v) => setState(() => mode = v),
                  itemBuilder: (_) => [
                    for (final v in ThemeMode.values)
                      PopupMenuItem(value: v, child: Text(v.name)),
                  ],
                ),
                IconButton(
                  onPressed: widget.logout,
                  icon: const Icon(Icons.logout),
                  tooltip: 'Sign out',
                ),
              ],
            ),
            body: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1320),
                child: content,
              ),
            ),
            bottomNavigationBar: Material(
              color: Theme.of(context).colorScheme.surface,
              child: Center(
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: NavigationBar(
                    backgroundColor: Theme.of(context).colorScheme.surface,
                    selectedIndex: page,
                    onDestinationSelected: (i) => setState(() => page = i),
                    destinations: [
                      for (var i = 0; i < labels.length; i++)
                        NavigationDestination(
                          icon: Icon(icons[i]),
                          label: labels[i],
                        ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class Teams extends StatefulWidget {
  final VoidCallback openLocal;
  final int section;
  final Map<String, dynamic> profile;
  const Teams({
    super.key,
    required this.openLocal,
    required this.profile,
    this.section = 0,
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
      builder: (ctx) => AlertDialog(
        title: const Text('Create worship team'),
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

  bool editable(Map t, List members) =>
      widget.profile['is_owner'] == true ||
      members.any(
        (m) =>
            m['team_id'] == t['id'] &&
            ['admin', 'editor'].contains(m['permission']),
      );
  Future<void> choose(List teams, List members, bool sets) async {
    if (teams.isEmpty) {
      await create();
      return;
    }
    final Map? t = teams.length == 1
        ? teams.first as Map
        : await showDialog<Map>(
            context: context,
            builder: (ctx) => SimpleDialog(
              title: const Text('Choose worship team'),
              children: [
                for (final team in teams)
                  SimpleDialogOption(
                    onPressed: () => Navigator.pop(ctx, team),
                    child: Text('${team['name']}'),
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
            )
          : SharedLibrary(
              teamId: t['id'].toString(),
              editable: editable(t, members),
            ),
    );
  }

  Future<void> chooseScheduling(List teams,{bool inbox=false}) async {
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
            builder: (ctx) => SimpleDialog(
              title: const Text('Choose worship team'),
              children: [
                for (final t in teams)
                  SimpleDialogOption(
                    onPressed: () => Navigator.pop(ctx, t),
                    child: Text('${t['name']}'),
                  ),
              ],
            ),
          );
    if (team != null && mounted) {
      await go(TeamSchedulingPage(teamId: team['id'].toString(),openInbox:inbox));
    }
  }

  Map? findTeam(List teams, dynamic id) {
    for (final t in teams) {
      if (t['id'] == id) return t as Map;
    }
    return null;
  }

  Widget action(
    IconData icon,
    String title,
    String subtitle,
    VoidCallback tap,
  ) => Card(
    child: ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: Icon(
        icon,
        size: 28,
        color: Theme.of(context).colorScheme.primary,
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_right),
      onTap: tap,
    ),
  );
  Widget heading(String title) => Padding(
    padding: const EdgeInsets.only(top: 22, bottom: 8),
    child: Text(
      title,
      style: Theme.of(context).textTheme.titleLarge
          ?.copyWith(fontWeight: FontWeight.bold),
    ),
  );
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final first = '${widget.profile['display_name'] ?? 'there'}'
        .trim()
        .split(' ')
        .first;
    return FutureBuilder<Map<String, dynamic>>(
      future: data,
      builder: (context, s) {
        final d = s.data;
        final teams = (d?['teams'] as List?) ?? [];
        final members = (d?['members'] as List?) ?? [];
        final services = (d?['services'] as List?) ?? [];
        final colors = theme.colorScheme;
        final localizations = MaterialLocalizations.of(context);
        Widget panel(Widget child) => Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: child,
        );
        Widget stat(IconData icon, String label, String value, Color tint) =>
            panel(
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: tint.withValues(alpha: .12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(icon, color: tint),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          value,
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(label, style: theme.textTheme.bodySmall),
                      ],
                    ),
                  ),
                ],
              ),
            );
        Widget serviceCard(Map service, bool featured) {
          final date = DateTime.tryParse('${service['service_date']}');
          final t = findTeam(teams, service['team_id']);
          final count = (service['song_ids'] as List?)?.length ?? 0;
          Future<void> open() async {
            if (t != null) {
              await openTeamService(
                context,
                t['id'].toString(),
                service['id'].toString(),
                editable(t, members),
              );
              refresh();
            }
          }

          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: t == null ? null : open,
              child: panel(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (featured)
                      Text(
                        'NEXT SERVICE',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: colors.primary,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1.2,
                        ),
                      ),
                    if (featured) const SizedBox(height: 16),
                    Row(
                      children: [
                        Container(
                          width: 66,
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            color: colors.primaryContainer,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            children: [
                              Text(
                                date == null
                                    ? '—'
                                    : localizations
                                          .formatMonthYear(date)
                                          .split(' ')
                                          .first
                                          .toUpperCase(),
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: colors.onPrimaryContainer,
                                ),
                              ),
                              Text(
                                date == null ? '—' : '${date.day}',
                                style: theme.textTheme.headlineMedium?.copyWith(
                                  color: colors.onPrimaryContainer,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${service['name']}',
                                style: theme.textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${t?['name'] ?? 'Worship team'} • $count ${count == 1 ? 'song' : 'songs'}',
                              ),
                              if (date != null)
                                Text(
                                  localizations.formatFullDate(date),
                                  style: theme.textTheme.bodySmall,
                                ),
                            ],
                          ),
                        ),
                        if (!featured)
                          IconButton(
                            onPressed: open,
                            icon: const Icon(Icons.chevron_right),
                          ),
                      ],
                    ),
                    if (featured) ...[
                      const SizedBox(height: 20),
                      FilledButton.icon(
                        onPressed: t == null ? null : open,
                        icon: const Icon(Icons.event_note),
                        label: const Text('Open service'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
        }

        final servicePanel = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: heading('Upcoming services')),
                TextButton(
                  onPressed: () => choose(teams, members, true),
                  child: const Text('View all'),
                ),
              ],
            ),
            if (d != null && services.isEmpty)
              panel(
                Column(
                  children: [
                    Icon(
                      Icons.event_available,
                      size: 40,
                      color: colors.primary,
                    ),
                    const SizedBox(height: 12),
                    const Text('No upcoming services'),
                    TextButton(
                      onPressed: () => choose(teams, members, true),
                      child: const Text('Open setlists'),
                    ),
                  ],
                ),
              ),
            for (var i = 0; i < services.length && i < 5; i++)
              serviceCard(services[i] as Map, i == 0),
          ],
        );
        final teamPanel = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: heading('Your worship teams')),
                TextButton.icon(
                  onPressed: create,
                  icon: const Icon(Icons.add),
                  label: const Text('New team'),
                ),
              ],
            ),
            for (final t in teams)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: panel(
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 24,
                            backgroundColor: colors.secondaryContainer,
                            foregroundColor: colors.onSecondaryContainer,
                            child: Text(
                              '${t['name']}'.isEmpty
                                  ? '?'
                                  : '${t['name']}'[0].toUpperCase(),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              '${t['name']}',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        editable(t, members)
                            ? 'Manage songs and services'
                            : 'View songs and services',
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: () => go(
                          TeamWorkspace(team: Map<String, dynamic>.from(t)),
                        ),
                        icon: const Icon(Icons.arrow_forward),
                        label: const Text('Open workspace'),
                      ),
                    ],
                  ),
                ),
              ),
            if (d != null && teams.isEmpty)
              panel(const Text('Create a team to start collaborating.')),
            heading('Workspace'),
            action(
              Icons.music_note,
              'Song library',
              'Browse arrangements',
              () => choose(teams, members, false),
            ),
            action(
              Icons.event_note,
              'Setlists',
              'Plan services',
              () => choose(teams, members, true),
            ),
            action(
              Icons.edit_note,
              'Personal roadmaps',
              'Private library on this device',
              widget.openLocal,
            ),
          ],
        );
        return RefreshIndicator(
          onRefresh: () async {
            refresh();
            await data;
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
            children: [
              if (widget.section == 0) ...[
                Text(
                  localizations.formatFullDate(DateTime.now()),
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Welcome back, $first',
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Your worship workspace',
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 16),
                if (s.hasError)
                  Card(
                    child: ListTile(
                      title: const Text('Unable to load dashboard'),
                      subtitle: Text('${s.error}'),
                      trailing: IconButton(
                        onPressed: refresh,
                        icon: const Icon(Icons.refresh),
                      ),
                    ),
                  ),
                if (s.connectionState == ConnectionState.waiting)
                  const LinearProgressIndicator(),
                LayoutBuilder(
                  builder: (context, c) {
                    final stats = [
                      stat(
                        Icons.groups_outlined,
                        'Worship teams',
                        d == null ? '—' : '${teams.length}',
                        colors.primary,
                      ),
                      stat(
                        Icons.event_available,
                        'Upcoming services',
                        d == null ? '—' : '${services.length}',
                        colors.tertiary,
                      ),
                    ];
                    return c.maxWidth >= 760
                        ? Row(
                            children: [
                              for (var i = 0; i < stats.length; i++) ...[
                                if (i > 0) const SizedBox(width: 16),
                                Expanded(child: stats[i]),
                              ],
                            ],
                          )
                        : Column(
                            children: [
                              for (final item in stats)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: item,
                                ),
                            ],
                          );
                  },
                ),
                LayoutBuilder(
                  builder: (context, c) => c.maxWidth >= 760
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(flex: 3, child: servicePanel),
                            const SizedBox(width: 24),
                            Expanded(flex: 2, child: teamPanel),
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [servicePanel, teamPanel],
                        ),
                ),
              ],
              if (widget.section == 1) ...[
                action(
                  Icons.event_available_outlined,
                  'Team scheduling',
                  'Calendar, assignments and service readiness',
                  () => chooseScheduling(teams),
                ),
                action(
                  Icons.notifications_none,
                  'Scheduling inbox',
                  'Invitations, service changes and upcoming reminders',
                  () => chooseScheduling(teams,inbox:true),
                ),
                servicePanel,
              ],
              if (widget.section == 2) ...[
                heading('Song libraries'),
                for (final t in teams)
                  action(
                    Icons.library_music,
                    '${t['name']}',
                    'Open song library',
                    () => go(
                      SharedLibrary(
                        teamId: t['id'].toString(),
                        editable: editable(t, members),
                      ),
                    ),
                  ),
              ],
              if (widget.section == 3) teamPanel,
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
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(24),
    children: [
      Text(
        'Account settings',
        style: Theme.of(context).textTheme.headlineMedium,
      ),
      Text('Username: ${widget.profile['username']} (permanent)'),
      const SizedBox(height: 20),
      TextField(
        controller: name,
        decoration: const InputDecoration(labelText: 'Display name'),
      ),
      FilledButton(
        onPressed: busy ? null : () => save(false),
        child: const Text('Save display name'),
      ),
      const SizedBox(height: 24),
      TextField(
        controller: pass,
        obscureText: true,
        decoration: const InputDecoration(labelText: 'New password'),
      ),
      FilledButton(
        onPressed: busy ? null : () => save(true),
        child: const Text('Change password'),
      ),
    ],
  );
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
      if (!s.hasData) return const Center(child: CircularProgressIndicator());
      final d = s.data!;
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(
            'Owner Studio',
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          SwitchListTile(
            title: const Text('Automatically approve new accounts'),
            value: d['settings']['auto_approve'] == true,
            onChanged: busy
                ? null
                : (v) => action('set_auto_approval', {'enabled': v}),
          ),
          const Divider(),
          const Text('Account requests and users'),
          for (final u in d['users'])
            Card(
              child: ListTile(
                title: Text(
                  '${u['display_name']}${u['is_owner'] == true ? ' (Owner)' : ''}',
                ),
                subtitle: Text('@${u['username']} • ${u['status']}'),
                trailing: u['is_owner'] == true
                    ? const Icon(Icons.workspace_premium)
                    : const Icon(Icons.chevron_right),
                onTap: busy || u['is_owner'] == true
                    ? null
                    : () async {
                        final v = await showDialog<String>(
                          context: context,
                          builder: (ctx) => SimpleDialog(
                            title: Text('${u['display_name']}'),
                            children: [
                              for (final v in [
                                'approved',
                                'declined',
                                'suspended',
                                'pending',
                              ])
                                SimpleDialogOption(
                                  onPressed: () => Navigator.pop(ctx, v),
                                  child: Text(v),
                                ),
                            ],
                          ),
                        );
                        if (v != null && mounted) {
                          final ok = await showDialog<bool>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              title: const Text('Confirm account change'),
                              content: Text('Set account status to $v?'),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(ctx, false),
                                  child: const Text('Cancel'),
                                ),
                                FilledButton(
                                  onPressed: () => Navigator.pop(ctx, true),
                                  child: const Text('Confirm'),
                                ),
                              ],
                            ),
                          );
                          if (ok == true && mounted)
                            await action('review_account', {
                              'target': u['id'],
                              'decision': v,
                            });
                        }
                      },
              ),
            ),
        ],
      );
    },
  );
}
