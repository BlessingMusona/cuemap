import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'cue_dialogs.dart';

class TeamAccountRequest {
  const TeamAccountRequest(this.username, this.displayName, this.permission);
  final String username;
  final String displayName;
  final String permission;
}

class TeamAccountCredentials {
  const TeamAccountCredentials(this.username, this.initialPassword);
  final String username;
  final String initialPassword;

  factory TeamAccountCredentials.fromResponse(dynamic value) {
    if (value is! Map || value['username'] is! String || value['initial_password'] is! String
        || (value['initial_password'] as String).isEmpty) {
      throw StateError('The server did not return account credentials. Contact the owner before retrying.');
    }
    return TeamAccountCredentials(value['username'] as String, value['initial_password'] as String);
  }
}

String? validateTeamUsername(String? value) {
  final username = (value ?? '').trim().toLowerCase();
  return RegExp(r'^[a-z0-9_]{3,32}$').hasMatch(username)
      ? null : 'Use 3–32 letters, digits or underscores.';
}

Future<TeamAccountRequest?> askTeamAccount(BuildContext context, String teamName) =>
  showDialog<TeamAccountRequest>(context: context, builder: (_) => _TeamAccountDialog(teamName: teamName));

Future<TeamAccountCredentials> createTeamAccount(SupabaseClient client, String teamId, TeamAccountRequest request) async {
  final response = await client.functions.invoke('create-team-account', body: {
    'team_id': teamId,
    'username': request.username,
    'display_name': request.displayName,
    'permission': request.permission,
  });
  return TeamAccountCredentials.fromResponse(response.data);
}

class _TeamAccountDialog extends StatefulWidget {
  const _TeamAccountDialog({required this.teamName});
  final String teamName;
  @override
  State<_TeamAccountDialog> createState() => _TeamAccountDialogState();
}

class _TeamAccountDialogState extends State<_TeamAccountDialog> {
  final form = GlobalKey<FormState>();
  final username = TextEditingController();
  final name = TextEditingController();
  String permission = 'viewer';
  @override
  void dispose() {
    username.dispose();
    name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return CueDialog(
      title: const Text('Create team account'),
      subtitle: widget.teamName,
      icon: Icons.person_add_alt_1_outlined,
      scrollable: true,
      content: SizedBox(width: 610, child: Form(
        key: form,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Member details', style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          Text('This account will be approved and added to your team.', style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          const SizedBox(height: 14),
          TextFormField(
            key: const ValueKey('create-team-display-name'),
            controller: name,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(labelText: 'Display name', prefixIcon: Icon(Icons.person_outline)),
            validator: (v) => (v ?? '').trim().isEmpty || (v ?? '').trim().length > 80 ? 'Enter a name of 1–80 characters.' : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            key: const ValueKey('create-team-username'),
            controller: username,
            autocorrect: false,
            enableSuggestions: false,
            textCapitalization: TextCapitalization.none,
            decoration: const InputDecoration(
              labelText: 'Username', prefixIcon: Icon(Icons.alternate_email),
              helperText: 'The new member uses this to sign in.',
            ),
            validator: validateTeamUsername,
          ),
          const Divider(height: 34),
          Text('Team permission', style: theme.textTheme.titleMedium),
          const SizedBox(height: 5),
          Text('Choose what this member can do in your team.', style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          const SizedBox(height: 12),
          CuePermissionPicker(value: permission, onChanged: (value) => setState(() => permission = value)),
          if (permission == 'admin') ...[
            const SizedBox(height: 12),
            const CueInfoCallout(
              icon: Icons.admin_panel_settings_outlined,
              text: 'Administrators can manage members, songs and services in this team.',
              caution: true,
            ),
          ],
          const SizedBox(height: 16),
          const CueInfoCallout(
            icon: Icons.lock_outline,
            text: 'CueMap Pro generates a secure initial password. Share it privately and ask the member to change it after signing in.',
          ),
        ]),
      )),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton.icon(
          onPressed: () {
            if (form.currentState?.validate() != true) return;
            Navigator.pop(context, TeamAccountRequest(username.text.trim().toLowerCase(), name.text.trim(), permission));
          },
          icon: const Icon(Icons.person_add_alt_1, size: 18),
          label: const Text('Create account'),
        ),
      ],
    );
  }
}

class _CredentialField extends StatelessWidget {
  const _CredentialField({required this.label, required this.value, required this.icon});
  final String label, value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        border: Border.all(color: colors.outlineVariant),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 21, color: colors.primary),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: theme.textTheme.labelLarge?.copyWith(color: colors.onSurfaceVariant)),
          const SizedBox(height: 6),
          SelectableText(value, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
        ])),
      ]),
    );
  }
}

Future<void> showTeamAccountCredentials(BuildContext context, TeamAccountCredentials credentials) =>
  showDialog<void>(context: context, barrierDismissible: false, builder: (ctx) => CueDialog(
    title: const Text('Account created'),
    subtitle: 'Sign-in credentials',
    icon: Icons.check_circle_outline,
    tone: CueDialogTone.success,
    scrollable: true,
    content: SizedBox(width: 510, child: Column(
      mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('The new member is approved and has been added to your team.'),
        const SizedBox(height: 16),
        _CredentialField(label: 'Username', value: credentials.username, icon: Icons.alternate_email),
        const SizedBox(height: 10),
        _CredentialField(label: 'Initial password', value: credentials.initialPassword, icon: Icons.lock_outline),
        const SizedBox(height: 16),
        const CueInfoCallout(
          icon: Icons.security_outlined,
          text: 'Copy these credentials now. CueMap Pro will not display this password again. Share it privately and ask the member to change it in Account settings.',
          caution: true,
        ),
      ],
    )),
    actions: [
      TextButton.icon(onPressed: () async {
        try {
          await Clipboard.setData(ClipboardData(text: 'Username: ${credentials.username}\nInitial password: ${credentials.initialPassword}'));
          if (ctx.mounted) ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('Credentials copied')));
        } catch (_) {
          if (ctx.mounted) ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('Select and copy the credentials manually.')));
        }
      }, icon: const Icon(Icons.copy), label: const Text('Copy credentials')),
      FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Done')),
    ],
  ));
