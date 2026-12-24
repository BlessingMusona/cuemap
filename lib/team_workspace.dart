import 'package:flutter/material.dart';

import 'shared_library.dart';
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
  const TeamWorkspace({super.key, required this.team});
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
        builder: (ctx, change) => AlertDialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 24,
          ),
          title: Row(
            children: [
              CircleAvatar(
                radius: 24,
                child: Icon(
                  member == null ? Icons.person_add_alt : Icons.person_outline,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      member == null
                          ? 'Invite a member'
                          : '${profile?['display_name'] ?? username}',
                      style: Theme.of(ctx).textTheme.titleLarge,
                    ),
                    Text(
                      member == null ? 'Set up team access' : '@$username',
                      style: Theme.of(ctx).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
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
                    for (final entry in const [
                      (
                        'admin',
                        'Administrator',
                        'Manage people, songs and services',
                        Icons.admin_panel_settings_outlined,
                      ),
                      (
                        'editor',
                        'Editor',
                        'Edit songs and services',
                        Icons.edit_note,
                      ),
                      (
                        'viewer',
                        'Viewer',
                        'View arrangements and add personal notes',
                        Icons.visibility_outlined,
                      ),
                    ])
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Material(
                          color: permission == entry.$1
                              ? Theme.of(ctx).colorScheme.primaryContainer
                              : Theme.of(ctx).colorScheme.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(12),
                          child: ListTile(
                            leading: Icon(entry.$4),
                            title: Text(entry.$2),
                            subtitle: Text(entry.$3),
                            trailing: Icon(
                              permission == entry.$1
                                  ? Icons.check_circle
                                  : Icons.radio_button_unchecked,
                            ),
                            onTap: !canEdit || founder || owner
                                ? null
                                : () => change(() {
                                    permission = entry.$1;
                                  }),
                          ),
                        ),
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

  bool people = false;
  String search = '';
  Future<void> openPage(Widget page) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
    refresh();
  }

  Future<void> remove(Map<String, dynamic> m) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove member?'),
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
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(people ? 'People' : '${widget.team['name']}'),
      actions: [
        IconButton(onPressed: refresh, icon: const Icon(Icons.refresh)),
      ],
    ),
    body: FutureBuilder<Map<String, dynamic>>(
      future: data,
      builder: (context, s) {
        if (s.hasError) return Center(child: Text('${s.error}'));
        if (!s.hasData) return const Center(child: CircularProgressIndicator());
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
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1000),
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                Text(
                  people ? 'Team members' : 'Services',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                Text(
                  people
                      ? 'Manage access and instrument assignments.'
                      : 'Prepare for your next worship gathering.',
                ),
                const SizedBox(height: 20),
                if (people) ...[
                  TextField(
                    onChanged: (v) => setState(() {
                      search = v;
                    }),
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search),
                      labelText: 'Find a member',
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (admin)
                    Align(
                      alignment: Alignment.centerRight,
                      child: FilledButton.icon(
                        onPressed: busy ? null : () => edit(),
                        icon: const Icon(Icons.person_add),
                        label: const Text('Add member'),
                      ),
                    ),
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
                      OutlinedButton.icon(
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
                  for (final r in upcoming)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: ListTile(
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
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ),
        );
      },
    ),
    bottomNavigationBar: NavigationBar(
      selectedIndex: people ? 1 : 0,
      onDestinationSelected: (i) => setState(() {
        people = i == 1;
      }),
      destinations: const [
        NavigationDestination(icon: Icon(Icons.event), label: 'Services'),
        NavigationDestination(icon: Icon(Icons.groups), label: 'People'),
      ],
    ),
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
