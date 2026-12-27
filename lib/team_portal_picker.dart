import 'package:flutter/material.dart';

import 'cuemap_design.dart';
import 'cue_dialogs.dart';

/// A directory entry is a presentation of a server-authorized team, not an
/// authentication credential. Supabase RLS remains the authority.
class TeamPortalOption {
  TeamPortalOption(Map<String, dynamic> row, this.permission)
      : team = Map<String, dynamic>.unmodifiable(row);
  final Map<String, dynamic> team;
  final String permission;
  String get id => team['id'].toString();
  String get name => (team['name'] ?? 'Worship team').toString();
  String get role => switch (permission) {
    'owner' => 'Owner access',
    'admin' => 'Administrator',
    'editor' => 'Editor',
    _ => 'Viewer',
  };
}

/// Filter the directory to memberships for this account; never offer another
/// user's memberships. Platform owners retain their existing server access.
List<TeamPortalOption> authorizedTeamPortals({
  required Iterable<Map<String, dynamic>> teams,
  required Iterable<Map<String, dynamic>> memberships,
  required String userId,
  required bool owner,
}) {
  final roles = <String, String>{
    for (final m in memberships)
      if (m['user_id'] == userId && m['team_id'] != null &&
          ['admin', 'editor', 'viewer'].contains(m['permission']))
        m['team_id'].toString(): m['permission'].toString(),
  };
  final unique = <String, TeamPortalOption>{};
  for (final t in teams) {
    final id = t['id'];
    if (id == null || '$id'.isEmpty || (!owner && !roles.containsKey('$id'))) continue;
    unique['$id'] = TeamPortalOption(t, owner ? 'owner' : roles['$id']!);
  }
  return unique.values.toList()
    ..sort((a, b) {
      final name = a.name.toLowerCase().compareTo(b.name.toLowerCase());
      return name == 0 ? a.id.compareTo(b.id) : name;
    });
}

/// The RPC may return void, a UUID or a row depending on the existing schema.
/// Only enter an ID that was actually returned in a fresh authorized directory.
TeamPortalOption? createdTeamPortal({
  required List<TeamPortalOption> before,
  required List<TeamPortalOption> after,
  required Object? result,
  required String name,
  required String userId,
}) {
  final old = before.map((t) => t.id).toSet();
  final candidates = after.where((t) =>
    !old.contains(t.id) && t.name == name && t.team['creator'] == userId).toList();
  final returned = result is String ? result : result is Map ? result['id']?.toString() : null;
  if (returned != null) {
    for (final team in candidates) {
      if (team.id == returned) return team;
    }
  }
  return candidates.length == 1 ? candidates.single : null;
}

class TeamPortalPicker extends StatefulWidget {
  const TeamPortalPicker({super.key, required this.name, required this.userId,
    required this.load, required this.createTeam, required this.onSelect,
    required this.onSignOut, required this.onPersonal, this.onAccount,
    this.onOwner, this.onAbout, this.onShare});
  final String name, userId;
  final Future<List<TeamPortalOption>> Function() load;
  final Future<Object?> Function(String) createTeam;
  final ValueChanged<TeamPortalOption> onSelect;
  final VoidCallback onSignOut, onPersonal;
  final VoidCallback? onAccount, onOwner, onAbout, onShare;

  @override
  State<TeamPortalPicker> createState() => _TeamPortalPickerState();
}

class _TeamPortalPickerState extends State<TeamPortalPicker> {
  late Future<List<TeamPortalOption>> _directory = widget.load();
  bool _busy = false;
  String? _notice;
  void _refresh() {
    if (!mounted || _busy) return;
    setState(() { _notice = null; _directory = widget.load(); });
  }

  Future<void> _enter(TeamPortalOption team) async {
    if (_busy) return;
    setState(() { _busy = true; _notice = null; });
    try {
      final fresh = await widget.load();
      if (!mounted) return;
      for (final current in fresh) {
        if (current.id == team.id) {
          widget.onSelect(current);
          return;
        }
      }
      setState(() {
        _directory = Future.value(fresh);
        _notice = 'You no longer have access to that team.';
      });
    } catch (_) {
      if (mounted) setState(() => _notice = 'Could not check team access. Please refresh and try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _create(List<TeamPortalOption> before) async {
    if (_busy) return;
    String input = '';
    final name = await showDialog<String>(context: context, builder: (dialog) =>
      StatefulBuilder(builder: (context, change) => CueDialog(
        title: const Text('Create a team portal'),
        subtitle: 'You will manage this team as its administrator.',
        icon: Icons.group_add_outlined,
        content: SizedBox(width: 400, child: TextField(
          autofocus: true, maxLength: 80,
          onChanged: (value) => change(() { input = value.trim(); }),
          decoration: const InputDecoration(labelText: 'Team name',
            hintText: 'e.g. Chapel Worship Team'),
          onSubmitted: (_) {
            if (input.isNotEmpty) Navigator.pop(dialog, input);
          },
        )),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Cancel')),
          FilledButton(onPressed: input.isEmpty ? null : () => Navigator.pop(dialog, input),
            child: const Text('Create portal')),
        ],
      )));
    if (!mounted || name == null || name.isEmpty || _busy) return;
    setState(() { _busy = true; _notice = null; });
    try {
      final result = await widget.createTeam(name);
      final fresh = await widget.load();
      if (!mounted) return;
      final team = createdTeamPortal(before: before, after: fresh, result: result,
        name: name, userId: widget.userId);
      setState(() {
        _directory = Future.value(fresh);
        _notice = team == null ? 'Team created. Choose its portal from the refreshed list.' : null;
      });
      if (team != null) widget.onSelect(team);
    } catch (_) {
      if (mounted) setState(() => _notice =
        'Could not confirm team creation. Refresh your teams before trying again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final name = widget.name.trim();
    final first = name.isEmpty ? '' : name.split(RegExp(r'\s+')).first;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Row(children: [
          const CueWaveLogo(size: 33), const SizedBox(width: 9),
          Flexible(child: CueMapWordmark(style: theme.textTheme.titleLarge)),
        ]),
        actions: [
          IconButton(onPressed: _busy ? null : _refresh, icon: const Icon(Icons.refresh),
            tooltip: 'Refresh teams'),
          PopupMenuButton<String>(
            tooltip: 'Account menu',
            enabled: !_busy,
            onSelected: (value) {
              switch (value) {
                case 'account': widget.onAccount?.call();
                case 'owner': widget.onOwner?.call();
                case 'about': widget.onAbout?.call();
                case 'share': widget.onShare?.call();
                case 'logout': widget.onSignOut();
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(enabled: false, child: Text(name.isEmpty ? 'Account' : name)),
              if (widget.onAccount != null) const PopupMenuItem(value: 'account', child: Text('Account settings')),
              if (widget.onOwner != null) const PopupMenuItem(value: 'owner', child: Text('Owner Studio')),
              if (widget.onShare != null) const PopupMenuItem(value: 'share', child: Text('Share CueMap Pro')),
              if (widget.onAbout != null) const PopupMenuItem(value: 'about', child: Text('About CueMap Pro')),
              const PopupMenuItem(value: 'logout', child: Text('Sign out')),
            ],
          ),
        ],
      ),
      body: FutureBuilder<List<TeamPortalOption>>(
        future: _directory,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const CueMapLoading(label: 'Finding your team portals…');
          }
          if (snapshot.hasError || !snapshot.hasData) {
            return WorkspaceCenteredPage(child: WorkspacePanel(child: Column(
              mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.cloud_off_outlined, size: 36),
                const SizedBox(height: 12),
                const Text('Could not load your teams. Check your connection.'),
                TextButton(onPressed: _refresh, child: const Text('Try again')),
                TextButton(onPressed: widget.onPersonal, child: const Text('Personal roadmaps')),
              ],
            )));
          }
          final teams = snapshot.data!;
          return WorkspacePage(maxWidth: 1000, children: [
            const SizedBox(height: 24),
            const Center(child: CueWaveLogo(size: 82)),
            const SizedBox(height: 14),
            Text(first.isEmpty ? 'Choose your workspace' : 'Welcome, $first',
              textAlign: TextAlign.center, style: theme.textTheme.headlineMedium),
            const SizedBox(height: 6),
            Text('Select a team portal to continue.',
              textAlign: TextAlign.center, style: theme.textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant)),
            const SizedBox(height: 30),
            WorkspaceHeading('Your team portals',
              action: FilledButton.icon(key: const ValueKey('create-team-portal'),
                onPressed: _busy ? null : () => _create(teams),
                icon: const Icon(Icons.add, size: 20), label: const Text('Create team'))),
            const SizedBox(height: 12),
            if (_busy) const LinearProgressIndicator(),
            if (_notice != null) ...[
              const SizedBox(height: 8),
              Semantics(liveRegion: true, child: Text(_notice!, style: theme.textTheme.bodyMedium)),
              const SizedBox(height: 8),
            ],
            if (teams.isEmpty)
              WorkspacePanel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const WorkspaceGlyph(Icons.group_add_outlined),
                const SizedBox(height: 10),
                Text('You are not in a team yet', style: theme.textTheme.titleMedium),
                const SizedBox(height: 6),
                const Text('Create your own portal or ask a team administrator to add your account.'),
              ]))
            else LayoutBuilder(builder: (context, box) {
              final columns = box.maxWidth >= 720 ? 2 : 1;
              final width = (box.maxWidth - (columns - 1) * 12) / columns;
              return Wrap(spacing: 12, runSpacing: 12, children: [
                for (final team in teams)
                  SizedBox(width: width, child: _PortalCard(team: team,
                    onTap: _busy ? null : () => _enter(team))),
              ]);
            }),
            const SizedBox(height: 22),
            WorkspacePanel(padding: const EdgeInsets.all(5), child: ListTile(
              leading: const WorkspaceGlyph(Icons.edit_note),
              title: const Text('Personal roadmaps'),
              subtitle: const Text('Your private library, independent of teams'),
              trailing: const Icon(Icons.chevron_right),
              onTap: _busy ? null : widget.onPersonal,
            )),
          ]);
        },
      ),
    );
  }
}

class _PortalCard extends StatelessWidget {
  const _PortalCard({required this.team, required this.onTap});
  final TeamPortalOption team;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Material(
      color: colors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colors.outlineVariant)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey('team-portal-${team.id}'),
        onTap: onTap,
        child: Padding(padding: const EdgeInsets.all(16), child: Row(children: [
          Container(width: 48, height: 48,
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(11),
              color: colors.primaryContainer),
            child: Icon(Icons.groups_outlined, size: 25, color: colors.onPrimaryContainer)),
          const SizedBox(width: 13),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(team.name, maxLines: 3, overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium),
            const SizedBox(height: 5),
            Text(team.role, style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
          ])),
          const SizedBox(width: 8),
          Icon(Icons.arrow_forward_rounded, color: colors.primary),
        ])),
      ),
    );
  }
}

/// Persistent context strip sits above the navigator, so the team identity is
/// visible from nested screens, on desktop and phones alike.
class ActiveTeamHeader extends StatelessWidget {
  const ActiveTeamHeader({super.key, required this.team, required this.onSwitch,
    this.blocked = false});
  final TeamPortalOption team;
  final VoidCallback onSwitch;
  final bool blocked;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    // Keep the identity and team switch on pushed phone routes without
    // introducing a second large toolbar above every page.
    if (MediaQuery.sizeOf(context).width < 600) {
      return Material(
        color: colors.surface,
        child: DecoratedBox(
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: colors.outlineVariant))),
          child: Tooltip(
            message: 'Switch team',
            child: InkWell(
              key: const ValueKey('switch-team-portal'),
              onTap: blocked ? null : onSwitch,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  child: Row(children: [
                    Icon(Icons.groups_outlined, size: 17, color: colors.primary),
                    const SizedBox(width: 8),
                    Expanded(child: Text(team.name,
                      key: const ValueKey('active-team-name'),
                      maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelLarge?.copyWith(color: colors.onSurfaceVariant))),
                    Icon(Icons.keyboard_arrow_down_rounded, size: 20, color: colors.primary),
                  ]),
                ),
              ),
            ),
          ),
        ),
      );
    }
    return Material(color: colors.surfaceContainerLow, child: DecoratedBox(
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: colors.outlineVariant))),
      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
        child: Row(children: [
          Icon(Icons.groups_outlined, size: 19, color: colors.primary),
          const SizedBox(width: 8),
          Expanded(child: Text(team.name, key: const ValueKey('active-team-name'),
            maxLines: 1, overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700))),
          const SizedBox(width: 8),
          TextButton.icon(key: const ValueKey('switch-team-portal'),
            onPressed: blocked ? null : onSwitch,
            icon: const Icon(Icons.swap_horiz_rounded, size: 18),
            label: const Text('Switch team')),
        ]),
      ),
    ));
  }
}
