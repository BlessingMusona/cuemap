import 'package:flutter/material.dart';

import 'cue_dialogs.dart';

import 'shared_library.dart';
import 'cuemap_design.dart';
import 'team_account_creation.dart';
import 'setlists.dart';
import 'scheduling.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

const _roleIcons = <String, IconData>{
  'Worship leader': Icons.mic,
  'Music director': Icons.queue_music,
  'Piano': Icons.piano,
  'Keys': Icons.piano,
  'Violin': Icons.music_note,
  'Acoustic guitar': Icons.music_note,
  'Electric guitar': Icons.electric_bolt,
  'Bass': Icons.music_note,
  'Drums': Icons.album,
  'Vocals': Icons.mic_none,
  'Production': Icons.tune,
};

class TeamWorkspace extends StatefulWidget {
  final Map<String, dynamic> team;
  final bool initialPeople;
  const TeamWorkspace({super.key, required this.team, this.initialPeople = false});
  @override
  State<TeamWorkspace> createState() => _TeamWorkspaceState();
}

class _TeamWorkspaceState extends State<TeamWorkspace> {
  final db = Supabase.instance.client;
  late Future<Map<String, dynamic>> data;
  bool busy = false;
  String get teamId => widget.team['id'] as String;
  Future<Map<String, dynamic>> load() async {
    final me = await db
        .from('profiles')
        .select()
        .eq('id', db.auth.currentUser!.id)
        .single();
    final members = await db
        .from('members')
        .select(
          'user_id,permission,instruments,profiles(username,display_name,is_owner,status)',
        )
        .eq('team_id', teamId);
    final admin =
        me['is_owner'] == true ||
        members.any(
          (m) => m['user_id'] == me['id'] && m['permission'] == 'admin',
        );
    final editable =
        admin ||
        members.any(
          (m) => m['user_id'] == me['id'] && m['permission'] == 'editor',
        );
    final services = await db
        .from('setlists')
        .select()
        .eq('team_id', teamId)
        .order('service_date', ascending: true);
    return {
      'members': members,
      'admin': admin,
      'editable': editable,
      'services': services,
    };
  }

  @override
  void initState() {
    super.initState();
    people = widget.initialPeople;
    data = load();
  }

  void refresh() {
    if (mounted)
      setState(() {
        data = load();
      });
  }

  Future<void> edit([Map<String, dynamic>? member, bool canEdit = true]) async {
    final profile = member?['profiles'] as Map<String, dynamic>?;
    String username = profile?['username'] as String? ?? '';
    String permission = member?['permission'] as String? ?? 'viewer';
    final roles = <String>{
      ...((member?['instruments'] as List?) ?? []).map((v) => v.toString()),
    };
    final founder =
        member != null && member['user_id'] == widget.team['creator'];
    final owner = profile?['is_owner'] == true;
    if (founder || owner) permission = 'admin';
    int tab = member == null ? 1 : 0;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, change) => CueDialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 24,
          ),
          title: Text(member == null ? 'Add existing member' : '${profile?['display_name'] ?? username}'),
          subtitle: member == null ? 'Add an existing CueMap Pro account' : '@$username',
          icon: member == null ? Icons.person_add_alt : Icons.person_outline,
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  SegmentedButton<int>(
                    segments: const [
                      ButtonSegment(value: 0, label: Text('Overview')),
                      ButtonSegment(value: 1, label: Text('Access')),
                      ButtonSegment(value: 2, label: Text('Instruments')),
                    ],
                    selected: {tab},
                    onSelectionChanged: (v) => change(() {
                      tab = v.first;
                    }),
                  ),
                  const SizedBox(height: 20),
                  if (tab == 0) ...[
                    Text(
                      'Team profile',
                      style: Theme.of(ctx).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Access: ${owner
                          ? 'Owner'
                          : founder
                          ? 'ADMIN'
                          : permission}',
                    ),
                    const SizedBox(height: 12),
                    Text(
                      roles.isEmpty
                          ? 'No instruments assigned'
                          : roles.join(' • '),
                    ),
                  ],
                  if (tab == 1) ...[
                    if (member == null)
                      TextFormField(
                        initialValue: username,
                        onChanged: (v) => change(() {
                          username = v;
                        }),
                        decoration: const InputDecoration(
                          labelText: 'Username',
                          prefixIcon: Icon(Icons.alternate_email),
                        ),
                      ),
                    const SizedBox(height: 16),
                    Text(
                      'Team access',
                      style: Theme.of(ctx).textTheme.titleMedium,
                    ),
                    const Text('Choose what this person can manage.'),
                    const SizedBox(height: 10),
                    CuePermissionPicker(
                      value: permission,
                      allowGrid: false,
                      onChanged: !canEdit || founder || owner ? null : (value) => change(() => permission = value),
                    ),
                    if (founder || owner)
                      const Text('Administrator access is protected.'),
                  ],
                  if (tab == 2) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Instrument roles',
                      style: Theme.of(ctx).textTheme.titleMedium,
                    ),
                    Text('${roles.length} selected • Choose all that apply'),
                    const SizedBox(height: 10),
                    for (final group in <String, List<String>>{
                      'Leadership': ['Worship leader', 'Music director'],
                      'Keys & strings': ['Piano', 'Keys', 'Violin'],
                      'Band': [
                        'Acoustic guitar',
                        'Electric guitar',
                        'Bass',
                        'Drums',
                      ],
                      'Voice & production': ['Vocals', 'Production'],
                      if (roles.any((r) => !_roleIcons.containsKey(r)))
                        'Other': roles
                            .where((r) => !_roleIcons.containsKey(r))
                            .toList(),
                    }.entries) ...[
                      Padding(
                        padding: const EdgeInsets.only(top: 12, bottom: 6),
                        child: Text(
                          group.key,
                          style: Theme.of(ctx).textTheme.labelLarge,
                        ),
                      ),
                      LayoutBuilder(
                        builder: (context, box) => Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final role in group.value)
                              SizedBox(
                                width: box.maxWidth >= 300
                                    ? (box.maxWidth - 8) / 2
                                    : box.maxWidth,
                                child: Material(
                                  color: roles.contains(role)
                                      ? Theme.of(ctx)
                                            .colorScheme
                                            .primaryContainer
                                      : Theme.of(ctx)
                                            .colorScheme
                                            .surfaceContainerLow,
                                  borderRadius: BorderRadius.circular(10),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(10),
                                    onTap: !canEdit
                                        ? null
                                        : () => change(() {
                                            if (!roles.add(role))
                                              roles.remove(role);
                                          }),
                                    child: Padding(
                                      padding: const EdgeInsets.all(10),
                                      child: Row(
                                        children: [
                                          Icon(
                                            _roleIcons[role] ??
                                                Icons.music_note,
                                            size: 20,
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(child: Text(role)),
                                          Icon(
                                            roles.contains(role)
                                                ? Icons.check_circle
                                                : Icons.add_circle_outline,
                                            size: 18,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),
          actions: [
            if (canEdit &&
                member != null &&
                !founder &&
                !owner &&
                member['user_id'] != db.auth.currentUser?.id)
              TextButton(
                onPressed: () {
                  Navigator.pop(ctx, false);
                  remove(member);
                },
                child: Text(
                  'Remove member',
                  style: TextStyle(color: Theme.of(ctx).colorScheme.error),
                ),
              ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(canEdit ? 'Cancel' : 'Close'),
            ),
            if (canEdit)
              FilledButton(
                onPressed: username.trim().isEmpty
                    ? null
                    : () => Navigator.pop(ctx, true),
                child: const Text('Save changes'),
              ),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => busy = true);
    try {
      await db.rpc(
        'set_member',
        params: {
          't': teamId,
          'member_username': username.trim().toLowerCase(),
          'member_permission': founder || owner ? 'admin' : permission,
          'roles': roles.toList(),
        },
      );
      refresh();
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> createAccount() async {
    if (busy) return;
    final request = await askTeamAccount(context, '${widget.team['name']}');
    if (!mounted || request == null || busy) return;
    setState(() => busy = true);
    try {
      final credentials = await createTeamAccount(db, teamId, request);
      if (!mounted) return;
      await showTeamAccountCredentials(context, credentials);
      refresh();
    } on FunctionException catch (e) {
      final details = e.details;
      final message = details is Map && details['error'] is String
        ? details['error'] as String : 'Account creation is unavailable. Ask the owner to deploy Phase 20.';
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Account creation could not be completed. Contact the owner before retrying.')));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  bool people = false;
  String search = '';
  Future<void> openPage(Widget page) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
    refresh();
  }

  Future<void> remove(Map<String, dynamic> m) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => CueDialog(
        title: const Text('Remove member?'), icon: Icons.person_remove_outlined, tone: CueDialogTone.danger,
        content: const Text('This person will lose team access.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      busy = true;
    });
    try {
      await db.rpc(
        'remove_team_member',
        params: {'t': teamId, 'target': m['user_id']},
      );
      refresh();
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted)
        setState(() {
          busy = false;
        });
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
    final desktop = box.maxWidth >= workspaceDesktopWidth;
    return PopScope(canPop: !busy, child: Scaffold(
    appBar: AppBar(
      title: Text('${widget.team['name']}', maxLines: 1, overflow: TextOverflow.ellipsis),
      bottom: desktop ? PreferredSize(
        preferredSize: const Size.fromHeight(60),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 4, 24, 12),
          child: Align(alignment: Alignment.centerLeft, child: SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('Services'), icon: Icon(Icons.event_outlined)),
              ButtonSegment(value: true, label: Text('People'), icon: Icon(Icons.groups_outlined)),
            ],
            selected: {people}, onSelectionChanged: (v) => setState(() => people = v.first),
          )),
        ),
      ) : null,
      actions: [
        IconButton(onPressed: busy ? null : refresh, icon: const Icon(Icons.refresh)),
      ],
    ),
    body: FutureBuilder<Map<String, dynamic>>(
      future: data,
      builder: (context, s) {
        if (s.hasError) return Center(child: Text('${s.error}'));
        if (!s.hasData) return const CueMapLoading(label: 'Loading team workspace…');
        final d = s.data!;
        final admin = d['admin'] == true;
        final editable = d['editable'] == true;
        final members = d['members'] as List;
        final now = DateTime.now();
        final today = DateTime(now.year, now.month, now.day);
        final upcoming = (d['services'] as List).where((r) {
          final date = DateTime.tryParse('${r['service_date']}');
          return date != null && !date.isBefore(today);
        }).toList();
        final colors = Theme.of(context).colorScheme;
        return WorkspacePage(maxWidth: 1280, children: [
                WorkspaceHeading(people ? (admin ? 'Team management' : 'Team members') : 'Services', large: true,
                  subtitle: people ? '${members.length} members' : '${upcoming.length} upcoming services'),
                const SizedBox(height: 20),
                if (people) ...[
                  if (admin) ...[
                    WorkspacePanel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const WorkspaceHeading('Manage access', subtitle: 'Add an existing account or create a new account for this team.'),
                      const SizedBox(height: 14),
                      Wrap(spacing: 10, runSpacing: 10, children: [
                        FilledButton.icon(onPressed: busy ? null : createAccount,
                          icon: const Icon(Icons.person_add_alt), label: const Text('Create account')),
                        OutlinedButton.icon(onPressed: busy ? null : () => edit(),
                          icon: const Icon(Icons.person_search_outlined), label: const Text('Add existing member')),
                      ]),
                      if (busy) ...[const SizedBox(height: 12), const LinearProgressIndicator()],
                    ])),
                    const SizedBox(height: 20),
                  ],
                  const WorkspaceHeading('Members'),
                  const SizedBox(height: 10),
                  TextField(
                    onChanged: (v) => setState(() => search = v),
                    decoration: const InputDecoration(prefixIcon: Icon(Icons.search), labelText: 'Find a member'),
                  ),
                  const SizedBox(height: 8),
                  for (final raw in members)
                    if ('${raw['profiles']} ${raw['instruments']} ${raw['permission']}'
                        .toLowerCase()
                        .contains(search.toLowerCase()))
                      _memberCard(Map<String, dynamic>.from(raw as Map), admin),
                ] else ...[
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      FilledButton.icon(
                        onPressed: () => openPage(
                          TeamSetlists(teamId: teamId, editable: editable),
                        ),
                        icon: const Icon(Icons.calendar_month),
                        label: Text(
                          editable ? 'Manage services' : 'All services',
                        ),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => openPage(
                          SharedLibrary(teamId: teamId, editable: editable),
                        ),
                        icon: const Icon(Icons.library_music),
                        label: const Text('Songs'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => openPage(TeamSchedulingPage(teamId: teamId)),
                        icon: const Icon(Icons.event_available_outlined),
                        label: const Text('Scheduling'),
                      ),
                      if (!desktop) OutlinedButton.icon(
                        onPressed: () => setState(() {
                          people = true;
                        }),
                        icon: const Icon(Icons.groups),
                        label: const Text('People'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 28),
                  Text(
                    'Upcoming services',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 12),
                  if (upcoming.isEmpty)
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(28),
                        child: Text(
                          'No upcoming services. Open services to plan your next gathering.',
                        ),
                      ),
                    ),
                  if (upcoming.isNotEmpty)
                    WorkspacePanel(padding: const EdgeInsets.all(4), child: Column(children: [
                      for (var i = 0; i < upcoming.length; i++) ...[
                        if (i > 0) const Divider(height: 1, indent: 14, endIndent: 14),
                        _teamServiceRow(upcoming[i] as Map, editable, colors),
                      ],
                    ])),
                ],
              ]);
      },
    ),
    bottomNavigationBar: desktop ? null : NavigationBar(
      selectedIndex: people ? 1 : 0,
      onDestinationSelected: (i) => setState(() { people = i == 1; }),
      destinations: const [
        NavigationDestination(icon: Icon(Icons.event), label: 'Services'),
        NavigationDestination(icon: Icon(Icons.groups), label: 'People'),
      ],
    ),
  ));
  });

  Widget _teamServiceRow(Map r, bool editable, ColorScheme colors) => ListTile(
                          leading: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: colors.primaryContainer,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(Icons.event),
                          ),
                          title: Text(
                            '${r['name']}',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          subtitle: Text(
                            "${r['service_date']}  •  ${(r['song_ids'] as List).length} songs",
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () async {
                            await openTeamService(
                              context,
                              teamId,
                              r['id'].toString(),
                              editable,
                            );
                            refresh();
                          },
                        );
  Widget _memberCard(Map<String, dynamic> m, bool admin) {
    final p = m['profiles'] as Map? ?? {};
    final founder = m['user_id'] == widget.team['creator'];
    final owner = p['is_owner'] == true;
    final label = owner
        ? 'Owner'
        : founder
        ? 'ADMIN'
        : '${m['permission']}';
    final roles = (m['instruments'] as List? ?? []).join(' • ');
    final colors = Theme.of(context).colorScheme;
    final name = '${p['display_name'] ?? 'Member'}';
    return Card(
      margin: const EdgeInsets.only(top: 10),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 12,
        ),
        onTap: busy ? null : () => openPage(MemberScheduleProfile(
          teamId: teamId,
          initialMember: m,
          onManage: admin ? (row) => edit(row, true) : null,
        )),
        leading: CircleAvatar(
          radius: 24,
          backgroundColor: colors.primaryContainer,
          child: owner
              ? const Icon(Icons.workspace_premium, color: Colors.amber)
              : Text(name.isEmpty ? '?' : name.substring(0, 1).toUpperCase()),
        ),
        title: Wrap(
          spacing: 10,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(name, style: Theme.of(context).textTheme.titleMedium),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: colors.secondaryContainer,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(label, style: Theme.of(context).textTheme.labelSmall),
            ),
          ],
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            '@${p['username'] ?? ''}${roles.isEmpty ? '' : '\n$roles'}',
          ),
        ),
        trailing: admin ? IconButton(
          onPressed: busy ? null : () => edit(m, true),
          icon: const Icon(Icons.edit_outlined),
          tooltip: 'Manage member access',
        ) : const Icon(Icons.chevron_right),
      ),
    );
  }
}
