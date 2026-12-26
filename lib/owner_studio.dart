import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'account_status_dialog.dart';
import 'cue_dialogs.dart';
import 'cuemap_design.dart';

typedef StudioMap = Map<String, dynamic>;

class StudioRequestException implements Exception {
  const StudioRequestException(this.status, this.message);
  final int status;
  final String message;
}

abstract class OwnerStudioClient {
  Future<StudioMap> request(String action, [StudioMap fields = const {}]);
}

class SupabaseOwnerStudioClient implements OwnerStudioClient {
  @override
  Future<StudioMap> request(String action, [StudioMap fields = const {}]) async {
    try {
      final result = await Supabase.instance.client.functions.invoke(
        'owner-studio', body: {'action': action, ...fields},
      );
      if (result.data is! Map) throw const StudioRequestException(503, 'Invalid Studio response.');
      return Map<String, dynamic>.from(result.data as Map);
    } on FunctionException catch (e) {
      final detail = e.details;
      throw StudioRequestException(e.status, detail is Map && detail['error'] is String
        ? detail['error'] as String : 'Owner Studio is unavailable. Check the backend deployment and try again.');
    }
  }
}

class OwnerStudio extends StatefulWidget {
  const OwnerStudio({super.key, this.client});
  final OwnerStudioClient? client;
  @override
  State<OwnerStudio> createState() => _OwnerStudioState();
}

class _OwnerStudioState extends State<OwnerStudio> {
  static const sections = [
    ('Overview', Icons.dashboard_outlined),
    ('Accounts', Icons.people_outline),
    ('Team portals', Icons.groups_outlined),
    ('Sharing analytics', Icons.share_outlined),
    ('Deployments', Icons.rocket_launch_outlined),
    ('Error center', Icons.monitor_heart_outlined),
    ('Audit log', Icons.history),
    ('Security', Icons.shield_outlined),
  ];
  late final OwnerStudioClient _api = widget.client ?? SupabaseOwnerStudioClient();
  final _password = TextEditingController();
  StudioMap? _settings;
  StudioMap _overview = {}, _listing = {}, _deploy = {};
  String? _token, _error;
  Timer? _timer;
  DateTime? _expires;
  bool _busy = false, _locked = true;
  int _page = 0, _offset = 0, _generation = 0;

  List<StudioMap> _rows(StudioMap data, String key) =>
    (data[key] as List? ?? const []).whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList();
  String _value(StudioMap data, String key) => data[key]?.toString() ?? '—';
  String _date(dynamic value) {
    final time = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
    if (time == null) return '—';
    return '${time.year}-${time.month.toString().padLeft(2, '0')}-${time.day.toString().padLeft(2, '0')}  ${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
  }

  @override
  void initState() {
    super.initState();
    unawaited(_bootstrap());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _password.dispose();
    // The token is memory-only; revoke it on leaving, best effort.
    final token = _token;
    if (token != null) unawaited(_revoke(token));
    super.dispose();
  }

  Future<void> _revoke(String token) async {
    try { await _api.request('lock', {'unlock_token': token}); } catch (_) {}
  }

  Future<StudioMap> _request(String action, [StudioMap fields = const {}]) =>
    _api.request(action, {...fields, if (_token != null) 'unlock_token': _token});

  void _clear() {
    _generation++;
    _timer?.cancel();
    _token = null;
    _expires = null;
    _locked = true;
    _overview = {};
    _listing = {};
    _deploy = {};
    _offset = 0;
    _page = 0;
    _busy = false;
    _password.clear();
  }

  void _fail(Object error, int generation) {
    if (!mounted || generation != _generation) return;
    setState(() {
      if (error is StudioRequestException && ([401, 423].contains(error.status) ||
          error.message == 'Approved platform owner access required.')) {
        _clear();
        if (error.status != 423) _settings = null;
      }
      _error = error is StudioRequestException ? error.message : 'Unable to connect to Owner Studio. Please retry.';
      _busy = false;
    });
  }

  Future<void> _bootstrap() async {
    final generation = ++_generation;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final response = await _api.request('status');
      if (!mounted || generation != _generation) return;
      final settings = Map<String, dynamic>.from(response['settings'] as Map);
      setState(() {
        _settings = settings;
        _locked = settings['lock_enabled'] != false;
        _busy = false;
      });
      if (!_locked) await _load();
    } catch (e) { _fail(e, generation); }
  }

  Future<void> _unlock() async {
    if (_busy || _password.text.isEmpty) return;
    final password = _password.text;
    _password.clear();
    final generation = ++_generation;
    setState(() { _busy = true; _error = null; });
    try {
      final response = await _api.request('unlock', {'password': password});
      if (!mounted || generation != _generation) {
        if (response['unlock_token'] is String) unawaited(_revoke(response['unlock_token'] as String));
        return;
      }
      final expires = DateTime.tryParse(response['expires_at']?.toString() ?? '');
      final settings = Map<String, dynamic>.from(response['settings'] as Map);
      final token = response['unlock_token'] as String?;
      if (settings['lock_enabled'] != false && (token == null || expires == null || !expires.isAfter(DateTime.now()))) {
        throw const StudioRequestException(423, 'Verification expired. Please try again.');
      }
      setState(() {
        _settings = settings;
        _token = token;
        _expires = expires;
        _locked = false;
        _busy = false;
      });
      if (expires != null) _timer = Timer(expires.difference(DateTime.now()), _lockNow);
      await _load();
    } catch (e) { _fail(e, generation); }
  }

  void _lockNow() {
    if (!mounted) return;
    final token = _token;
    setState(() { _clear(); _error = null; });
    if (token != null) unawaited(_revoke(token));
  }

  Future<void> _load() async {
    if (_locked || _busy) return;
    final generation = ++_generation;
    setState(() { _busy = true; _error = null; });
    try {
      final overview = await _request('overview');
      StudioMap listing = {}, deploy = {};
      final section = switch (_page) {1 => 'accounts', 2 => 'teams', 5 => 'errors', 6 => 'audit', _ => null};
      if (section != null) listing = await _request(section, {'offset': _offset});
      if (_page == 4) deploy = await _request('deployments');
      if (!mounted || generation != _generation) return;
      setState(() {
        _overview = overview; _listing = listing; _deploy = deploy;
        _settings = Map<String, dynamic>.from(overview['settings'] as Map);
        _busy = false;
      });
    } catch (e) { _fail(e, generation); }
  }

  void _select(int page) {
    if (_busy || _locked || page == _page) return;
    setState(() { _page = page; _offset = 0; _listing = {}; _deploy = {}; });
    unawaited(_load());
  }

  Future<bool> _confirm(String title, String description, {bool danger = false}) async =>
    await showDialog<bool>(context: context, builder: (ctx) => CueDialog(
      title: Text(title), icon: Icons.admin_panel_settings_outlined,
      tone: danger ? CueDialogTone.danger : CueDialogTone.standard,
      content: SizedBox(width: 420, child: Text(description)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Confirm')),
      ],
    )) == true;

  Future<void> _change(String action, StudioMap fields, {bool reset = false}) async {
    if (_busy || _locked) return;
    final generation = ++_generation;
    setState(() { _busy = true; _error = null; });
    try {
      final response = await _request(action, fields);
      if (!mounted || generation != _generation) return;
      setState(() => _busy = false);
      if (reset) {
        setState(() { _clear(); _settings = null; });
        await _bootstrap();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(response['message']?.toString() ?? 'Changes saved.')));
        await _load();
      }
    } catch (e) { _fail(e, generation); }
  }

  @override
  Widget build(BuildContext context) {
    if (_settings == null || _locked) return _gate();
    final colors = Theme.of(context).colorScheme;
    return PopScope(
      canPop: !_busy,
      child: LayoutBuilder(builder: (context, box) {
        final wide = box.maxWidth >= 900;
        final body = Column(children: [
          if (_busy) const LinearProgressIndicator(minHeight: 2),
          Expanded(child: WorkspacePage(children: [
            WorkspaceHeading(sections[_page].$1, large: true,
              subtitle: _page == 0 ? 'Manage CueMap Pro across all team portals.' : null,
              action: Wrap(spacing: 8, runSpacing: 8, children: [
                if (_settings?['lock_enabled'] == true)
                  OutlinedButton.icon(onPressed: _lockNow, icon: const Icon(Icons.lock_outline), label: const Text('Lock Studio')),
                OutlinedButton.icon(onPressed: _busy ? null : _load, icon: const Icon(Icons.refresh), label: const Text('Refresh')),
              ])),
            const SizedBox(height: 18),
            if (_error != null) ...[
              WorkspacePanel(child: Text(_error!, style: TextStyle(color: colors.error))),
              const SizedBox(height: 12),
            ],
            if (_overview.isEmpty && _busy) const CueMapLoading(label: 'Loading Owner Studio…')
            else if (_overview.isNotEmpty) ..._content(),
          ])),
        ]);
        return wide ? Row(children: [
          SizedBox(width: 230, child: ColoredBox(color: colors.surface, child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(padding: const EdgeInsets.all(22), child: Row(children: [
                const WorkspaceGlyph(Icons.admin_panel_settings_outlined),
                const SizedBox(width: 10),
                Expanded(child: Text('Owner Studio', style: Theme.of(context).textTheme.titleMedium)),
              ])),
              Expanded(child: ListView(children: [
              for (var i = 0; i < sections.length; i++)
                Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2), child: ListTile(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                  selected: _page == i, selectedTileColor: colors.primaryContainer,
                  leading: Icon(sections[i].$2), title: Text(sections[i].$1),
                  onTap: _busy ? null : () => _select(i),
                )),
              ])),
              Padding(padding: const EdgeInsets.all(16), child: Text(
                _settings?['lock_enabled'] == true ? 'Verified owner session' : 'Owner access · lock off',
                style: Theme.of(context).textTheme.bodySmall)),
            ],
          ))),
          const VerticalDivider(width: 1),
          Expanded(child: body),
        ]) : Column(children: [
          SingleChildScrollView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.all(10), child: Row(
            children: [for (var i = 0; i < sections.length; i++) Padding(
              padding: const EdgeInsets.only(right: 8), child: ChoiceChip(
                avatar: Icon(sections[i].$2, size: 18), label: Text(sections[i].$1),
                selected: _page == i, onSelected: _busy ? null : (_) => _select(i),
              ))],
          )),
          Expanded(child: body),
        ]);
      }),
    );
  }

  Widget _gate() => WorkspaceCenteredPage(maxWidth: 480, child: WorkspacePanel(
    padding: const EdgeInsets.all(30), child: Column(mainAxisSize: MainAxisSize.min, children: [
      const CueWaveLogo(size: 96), const SizedBox(height: 18),
      const WorkspaceHeading('Owner Studio', large: true, subtitle: 'Private platform administration'),
      const SizedBox(height: 20),
      if (_error != null) ...[Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)), const SizedBox(height: 12)],
      if (_settings == null) ...[
        if (_busy) const CueWaveLoadingMark(size: 48) else FilledButton(onPressed: _bootstrap, child: const Text('Retry connection')),
      ] else ...[
        const Text('Verify your existing CueMap Pro account password to continue.'),
        const SizedBox(height: 16),
        TextField(controller: _password, obscureText: true, enabled: !_busy,
          autofillHints: const [AutofillHints.password],
          decoration: const InputDecoration(labelText: 'Account password', prefixIcon: Icon(Icons.lock_outline)),
          onSubmitted: (_) => _unlock()),
        const SizedBox(height: 16),
        SizedBox(width: double.infinity, child: FilledButton.icon(
          onPressed: _busy ? null : _unlock, icon: const Icon(Icons.lock_open),
          label: Text(_busy ? 'Verifying…' : 'Unlock Studio'))),
      ],
    ]),
  ));

  Widget _metric(String label, String value, IconData icon, {VoidCallback? onTap}) => WorkspacePanel(child: InkWell(
    borderRadius: BorderRadius.circular(8), onTap: onTap, child: Row(children: [
      WorkspaceGlyph(icon), const SizedBox(width: 14),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(value, style: Theme.of(context).textTheme.headlineSmall),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ])),
      if (onTap != null) const Icon(Icons.chevron_right, size: 18),
    ]),
  ));

  Widget _grid(List<Widget> cards) => LayoutBuilder(builder: (_, box) {
    final columns = box.maxWidth >= 1150 ? 4 : box.maxWidth >= 580 ? 2 : 1;
    final width = (box.maxWidth - (columns - 1) * 12) / columns;
    return Wrap(spacing: 12, runSpacing: 12, children: [for (final card in cards) SizedBox(width: width, child: card)]);
  });

  Widget _panelList(List<Widget> children, String empty) => WorkspacePanel(
    padding: const EdgeInsets.all(4), child: children.isEmpty ? Padding(padding: const EdgeInsets.all(20), child: Text(empty)) :
      Column(children: [for (var i = 0; i < children.length; i++) ...[
        if (i > 0) const Divider(height: 1, indent: 12, endIndent: 12), children[i],
      ]]),
  );

  Widget _heading(String title, [String? subtitle]) => Padding(padding: const EdgeInsets.only(top: 22, bottom: 10),
    child: WorkspaceHeading(title, subtitle: subtitle));

  List<Widget> _content() => switch (_page) {
    0 => _overviewPage(), 1 => _accountsPage(), 2 => _teamsPage(),
    3 => _sharingPage(), 4 => _deployPage(), 5 => _errorsPage(),
    6 => _auditPage(), _ => _securityPage(),
  };

  List<Widget> _overviewPage() => [
    _grid([
      _metric('Registered accounts', _value(_overview, 'accounts'), Icons.people_outline, onTap: () => _select(1)),
      _metric('Team portals', _value(_overview, 'teams'), Icons.groups_outlined, onTap: () => _select(2)),
      _metric('Copy-link actions', _value(_overview, 'copies'), Icons.link, onTap: () => _select(3)),
      _metric('Unresolved client errors', _value(_overview, 'errors'), Icons.error_outline, onTap: () => _select(5)),
    ]),
    _heading('Account access'),
    _grid([
      for (final status in ['approved', 'pending', 'suspended', 'declined'])
        _metric(accountStatusLabel(status), _value(_overview, status), Icons.person_outline, onTap: () => _select(1)),
    ]),
    _heading('Deployment operations'),
    WorkspacePanel(child: ListTile(contentPadding: EdgeInsets.zero,
      leading: const WorkspaceGlyph(Icons.rocket_launch_outlined),
      title: const Text('GitHub Actions'),
      subtitle: Text(_settings?['github_configured'] == true
        ? (_settings?['deployments_enabled'] == true ? 'Integration configured · dispatch enabled' : 'Integration configured · read only')
        : 'GitHub integration not configured'),
      trailing: const Icon(Icons.chevron_right), onTap: () => _select(4))),
    _heading('Recent owner activity'),
    _panelList(_auditTiles(_rows(_overview, 'audit')), 'No Studio activity recorded yet.'),
  ];

  Widget _pagination() {
    final total = (_listing['total'] as num?)?.toInt() ?? 0;
    return Padding(padding: const EdgeInsets.only(top: 12), child: Wrap(
      alignment: WrapAlignment.end, crossAxisAlignment: WrapCrossAlignment.center, spacing: 12, children: [
        Text(total == 0 ? '0 results' : '${_offset + 1}–${(_offset + 50).clamp(0, total)} of $total'),
        IconButton(tooltip: 'Previous page', onPressed: _busy || _offset == 0 ? null : () {
          setState(() => _offset -= 50); unawaited(_load());
        }, icon: const Icon(Icons.chevron_left)),
        IconButton(tooltip: 'Next page', onPressed: _busy || _offset + 50 >= total ? null : () {
          setState(() => _offset += 50); unawaited(_load());
        }, icon: const Icon(Icons.chevron_right)),
      ],
    ));
  }

  List<Widget> _accountsPage() => [
    WorkspacePanel(child: SwitchListTile(contentPadding: EdgeInsets.zero,
      secondary: const WorkspaceGlyph(Icons.verified_user_outlined),
      title: const Text('Automatically approve new accounts'),
      subtitle: const Text('Applies to new registrations.'),
      value: _overview['auto_approve'] == true,
      onChanged: _busy ? null : (value) async {
        if (await _confirm('Change account approval?', value ? 'New registrations will be automatically approved.' : 'New registrations will require approval.') && mounted) {
          await _change('auto_approval', {'enabled': value});
        }
      })),
    _heading('Registered users', 'Select a non-owner account to manage access.'),
    _panelList(_rows(_listing, 'rows').map((u) => ListTile(
      leading: WorkspaceGlyph(u['is_owner'] == true ? Icons.workspace_premium : Icons.person_outline),
      title: Text('${u['display_name'] ?? 'Account'}${u['is_owner'] == true ? ' (Owner)' : ''}'),
      subtitle: Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center,
        children: [Text('@${u['username']}'), AccountStatusBadge(_value(u, 'status'))]),
      trailing: const Icon(Icons.chevron_right),
      onTap: _busy || u['is_owner'] == true ? null : () => _review(u),
    )).toList(), _busy ? 'Loading accounts…' : 'No accounts to display.'),
    _pagination(),
  ];

  Future<void> _review(StudioMap user) async {
    final status = await showDialog<String>(context: context, builder: (_) => AccountStatusDialog(
      name: _value(user, 'display_name'), username: _value(user, 'username'), currentStatus: _value(user, 'status')));
    if (status == null || !mounted || _locked) return;
    if (await _confirm('Confirm account change', accountStatusDescription(status), danger: ['declined', 'suspended'].contains(status)) && mounted) {
      await _change('review_account', {'target': user['id'], 'decision': status});
    }
  }

  List<Widget> _teamsPage() => [
    _metric('Registered team portals', _value(_overview, 'teams'), Icons.groups_outlined),
    _heading('Teams', 'Manage individual members from their own team workspace.'),
    _panelList(_rows(_listing, 'rows').map((t) => ListTile(
      leading: const WorkspaceGlyph(Icons.groups_outlined), title: Text(_value(t, 'name')),
      subtitle: Text('${_value(t, 'member_count')} members'),
    )).toList(), _busy ? 'Loading teams…' : 'No team portals yet.'),
    _pagination(),
  ];

  List<Widget> _sharingPage() => [
    _grid([
      _metric('App link copies', _value(_overview, 'copies'), Icons.link),
      _metric('Invitation message copies', _value(_overview, 'invites'), Icons.content_copy),
    ]),
    _heading('Measurement'),
    const WorkspacePanel(child: Text('Counts successful in-app copy actions recorded after this update by signed-in, approved accounts. They do not measure actual messages sent, link opens, unique recipients, external shares or historical activity.')),
  ];

  Widget _copyAction(String? url) => IconButton(tooltip: 'Copy GitHub details link',
    onPressed: url == null || !url.startsWith('https://github.com/BlessingMusona/cuemap/') ? null : () async {
      await Clipboard.setData(ClipboardData(text: url));
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('GitHub link copied.')));
    }, icon: const Icon(Icons.link));

  List<Widget> _deployPage() => [
    WorkspacePanel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(_settings?['deployments_enabled'] == true ? 'Deployment controls enabled' : 'Read-only deployment monitor',
        style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 8),
      const Text('Test builds use development. Web publishing uses main. Native store publishing is not included.'),
      const SizedBox(height: 14),
      Wrap(spacing: 8, runSpacing: 8, children: [
        FilledButton.icon(onPressed: _busy || _settings?['deployments_enabled'] != true ? null : _chooseBuild,
          icon: const Icon(Icons.build_outlined), label: const Text('New test build')),
        OutlinedButton.icon(onPressed: _busy || _settings?['deployments_enabled'] != true ? null : () async {
          if (await _confirm('Publish web app?', 'Request the GitHub Pages workflow on main. This may update the public website.', danger: true) && mounted) {
            await _change('publish_web', {'confirm': true});
          }
        }, icon: const Icon(Icons.public), label: const Text('Publish web')),
      ]),
      for (final notice in _deploy['notices'] as List? ?? const [])
        Padding(padding: const EdgeInsets.only(top: 10), child: Text('$notice', style: TextStyle(color: Theme.of(context).colorScheme.error))),
    ])),
    _heading('Recent workflow runs', 'Development builds and main web deployments'),
    _panelList(_rows(_deploy, 'runs').map((r) => ListTile(
      leading: WorkspaceGlyph(r['conclusion'] == 'failure' ? Icons.error_outline : r['conclusion'] == 'success' ? Icons.check_circle_outline : Icons.schedule),
      title: Text(_value(r, 'title')), subtitle: Text('${_value(r, 'name')} · ${_value(r, 'branch')} · ${(r['conclusion'] as String? ?? '').isEmpty ? _value(r, 'status') : r['conclusion']}\n${_date(r['created_at'])}'),
      trailing: _copyAction(r['url'] as String?),
    )).toList(), _busy ? 'Loading workflow runs…' : 'No runs returned. Check the integration notices above.'),
    _heading('Latest build and deployment jobs'),
    _panelList(_rows(_deploy, 'jobs').map((j) {
      final failed = _rows(j, 'steps').where((s) => s['conclusion'] == 'failure').map((s) => _value(s, 'name')).join(', ');
      return ListTile(leading: WorkspaceGlyph(j['conclusion'] == 'failure' ? Icons.error_outline : Icons.task_alt),
        title: Text(_value(j, 'name')), subtitle: Text('${(j['conclusion'] as String? ?? '').isEmpty ? _value(j, 'status') : j['conclusion']}${failed.isEmpty ? '' : '\nFailed: $failed'}'),
        trailing: _copyAction(j['url'] as String?));
    }).toList(), 'No job details returned.'),
    _heading('Build artifacts', 'Open the corresponding GitHub run to download.'),
    _panelList(_rows(_deploy, 'artifacts').map((a) => ListTile(
      leading: const WorkspaceGlyph(Icons.inventory_2_outlined), title: Text(_value(a, 'name')),
      subtitle: Text(a['expired'] == true ? 'Expired' : '${((a['size'] as num? ?? 0) / 1048576).toStringAsFixed(1)} MB'),
      trailing: _copyAction(a['url'] as String?),
    )).toList(), 'No artifacts returned.'),
  ];

  Future<void> _chooseBuild() async {
    final platform = await showDialog<String>(context: context, builder: (ctx) => SimpleDialog(
      title: const Text('Choose test build'),
      children: [for (final option in ['all', 'android', 'linux', 'windows', 'web'])
        SimpleDialogOption(onPressed: () => Navigator.pop(ctx, option), child: Text(option == 'all' ? 'All platforms' : option))],
    ));
    if (platform == null || !mounted || _locked) return;
    if (await _confirm('Request $platform build?', 'GitHub will run the development test build workflow. No public release will be created.') && mounted) {
      await _change('build', {'platform': platform, 'confirm': true});
    }
  }

  List<Widget> _errorsPage() => [
    _metric('Unresolved reported errors', _value(_overview, 'errors'), Icons.monitor_heart_outlined),
    _heading('Client incidents', 'Only fixed error categories, platform, app version and time are collected. Not full crash logs.'),
    _panelList(_rows(_listing, 'rows').map((e) => ListTile(
      leading: const WorkspaceGlyph(Icons.error_outline),
      title: Text(e['error_code'] == 'flutter_framework' ? 'Flutter framework error' : 'Uncaught runtime error'),
      subtitle: Text('${_value(e, 'platform')} · v${_value(e, 'app_version')} · ${_date(e['created_at'])}'),
      trailing: e['resolved_at'] != null ? const Text('Resolved') : TextButton(
        onPressed: _busy ? null : () async {
          if (await _confirm('Mark incident resolved?', 'This acknowledges the incident; it does not fix the underlying bug.') && mounted) {
            await _change('resolve_error', {'id': e['id']});
          }
        }, child: const Text('Resolve')),
    )).toList(), _busy ? 'Loading errors…' : 'No client incidents recorded.'),
    _pagination(),
    _heading('Build failures'),
    WorkspacePanel(child: ListTile(leading: const WorkspaceGlyph(Icons.build_outlined),
      title: const Text('View deployment jobs and failed steps'),
      trailing: const Icon(Icons.chevron_right), onTap: () => _select(4))),
  ];

  List<Widget> _auditTiles(List<StudioMap> rows) => rows.map((r) => ListTile(
    leading: const WorkspaceGlyph(Icons.history),
    title: Text(_value(r, 'action').replaceAll('_', ' ')),
    subtitle: Text('${_date(r['created_at'])}${(r['target']?.toString() ?? '').isEmpty ? '' : '\n${r['target']}'}'),
  )).toList();

  List<Widget> _auditPage() => [
    const WorkspacePanel(child: Text('Owner Studio actions recorded since installation. This is an operational audit history, not a tamper-proof compliance log.')),
    const SizedBox(height: 14),
    _panelList(_auditTiles(_rows(_listing, 'rows')), _busy ? 'Loading activity…' : 'No Studio actions recorded.'),
    _pagination(),
  ];

  List<Widget> _securityPage() {
    final enabled = _settings?['lock_enabled'] == true;
    final minutes = (_settings?['lock_minutes'] as num?)?.toInt() ?? 10;
    return [
      WorkspacePanel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SwitchListTile(contentPadding: EdgeInsets.zero,
          title: const Text('Require password verification'),
          subtitle: const Text('Adds a second verification gate to Owner Studio. Owner-only authorization is always required.'),
          value: enabled, onChanged: _busy ? null : (value) async {
            if (await _confirm(value ? 'Enable Studio lock?' : 'Disable Studio lock?',
              value ? 'The Studio will close and require your existing password.' : 'Your approved owner session can enter Studio without re-entering your password.', danger: !value) && mounted) {
              await _change('set_lock', {'enabled': value, 'minutes': minutes}, reset: true);
            }
          }),
        const Divider(),
        ListTile(contentPadding: EdgeInsets.zero, title: const Text('Verification duration'),
          subtitle: const Text('Expires after a fixed time, even during use.'),
          trailing: DropdownButton<int>(value: minutes, items: [for (final v in [5, 10, 30]) DropdownMenuItem(value: v, child: Text('$v min'))],
            onChanged: !enabled || _busy ? null : (v) async {
              if (v != null && await _confirm('Change verification duration?', 'The Studio will lock and require verification again.') && mounted) {
                await _change('set_lock', {'enabled': true, 'minutes': v}, reset: true);
              }
            })),
        if (_expires != null) Text('Verified until ${_date(_expires!.toIso8601String())}'),
      ])),
      _heading('Access boundaries'),
      const WorkspacePanel(child: Text('Platform authorization is checked by Supabase on every Studio request. The optional lock protects this Studio interface and its new API, not existing team administrator tools. Deployment credentials remain on the server.')),
    ];
  }
}
