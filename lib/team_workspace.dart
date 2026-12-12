import 'package:flutter/material.dart';

import 'shared_library.dart';
import 'setlists.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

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
    return {'members': members, 'admin': admin, 'editable': editable};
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

  Future<void> edit([Map<String, dynamic>? member]) async {
    final profile = member?['profiles'] as Map<String, dynamic>?;
    String username = profile?['username'] as String? ?? '';
    String permission = member?['permission'] as String? ?? 'viewer';
    final roles = <String>{
      ...((member?['instruments'] as List?) ?? []).map((v) => v.toString()),
    };
    final founder = member?['user_id'] == widget.team['creator'];
    final owner = profile?['is_owner'] == true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, change) => AlertDialog(
          title: Text(member == null ? 'Add team member' : 'Edit team member'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextFormField(
                    initialValue: username,
                    readOnly: member != null,
                    onChanged: (v) => username = v,
                    decoration: const InputDecoration(labelText: 'Username'),
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    value: permission,
                    items: [
                      for (final p in ['admin', 'editor', 'viewer'])
                        DropdownMenuItem(value: p, child: Text(p)),
                    ],
                    onChanged: founder || owner
                        ? null
                        : (v) => change(() => permission = v!),
                    decoration: const InputDecoration(labelText: 'Permission'),
                  ),
                  const SizedBox(height: 16),
                  const Text('Instrument roles'),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final role in {
                        ...roles,
                        'Worship leader',
                        'Vocals',
                        'Keys',
                        'Drums',
                        'Bass',
                        'Acoustic guitar',
                        'Electric guitar',
                        'Music director',
                        'Production',
                      })
                        FilterChip(
                          label: Text(role),
                          selected: roles.contains(role),
                          onSelected: (v) => change(() {
                            if (v) {
                              roles.add(role);
                            } else {
                              roles.remove(role);
                            }
                          }),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Save'),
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

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text('${widget.team['name']}'),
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
        final members = d['members'] as List;
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1000),
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                Text(
                  'Team workspace',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const Text(
                  'Manage your worship team and instrument assignments.',
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => SharedLibrary(
                        teamId: teamId,
                        editable: d['editable'] == true,
                      ),
                    ),
                  ),
                  icon: const Icon(Icons.library_music),
                  label: const Text('Team song library'),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => TeamSetlists(
                        teamId: teamId,
                        editable: d['editable'] == true,
                      ),
                    ),
                  ),
                  icon: const Icon(Icons.queue_music),
                  label: const Text('Team setlists'),
                ),
                const SizedBox(height: 24),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Members (${members.length})',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    if (admin)
                      FilledButton.icon(
                        onPressed: busy ? null : () => edit(),
                        icon: const Icon(Icons.person_add),
                        label: const Text('Add member'),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                for (final raw in members)
                  _memberCard(Map<String, dynamic>.from(raw as Map), admin),
              ],
            ),
          ),
        );
      },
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
    return Card(
      child: ListTile(
        leading: Icon(
          owner ? Icons.workspace_premium : Icons.person,
          color: owner ? Colors.amber : null,
        ),
        title: Text('${p['display_name'] ?? 'Member'} ($label)'),
        subtitle: Text(
          '@${p['username'] ?? ''}${roles.isEmpty ? '' : '\n$roles'}',
        ),
        isThreeLine: roles.isNotEmpty,
        trailing: admin
            ? IconButton(
                onPressed: busy ? null : () => edit(m),
                icon: const Icon(Icons.edit),
              )
            : null,
      ),
    );
  }
}
