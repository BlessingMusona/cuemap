import 'package:flutter/material.dart';

import 'cue_dialogs.dart';

class _StatusOption {
  const _StatusOption(this.value, this.label, this.description, this.icon);
  final String value, label, description;
  final IconData icon;

  Color ink(ColorScheme colors) => switch (value) {
    'approved' => colors.brightness == Brightness.dark
        ? const Color(0xff9adbb6) : const Color(0xff247047),
    'declined' => colors.error,
    'suspended' => colors.brightness == Brightness.dark
        ? const Color(0xffffbb86) : const Color(0xffa04f1b),
    _ => colors.primary,
  };
}

const _statuses = [
  _StatusOption('approved', 'Approved', 'Allow this account to access CueMap Pro.', Icons.check_circle_outline),
  _StatusOption('declined', 'Declined', 'Deny this account access.', Icons.cancel_outlined),
  _StatusOption('suspended', 'Suspended', 'Temporarily block this account’s access.', Icons.pause_circle_outline),
  _StatusOption('pending', 'Pending', 'Require account approval before access.', Icons.schedule_outlined),
];

_StatusOption _status(String value) => _statuses.firstWhere(
  (status) => status.value == value,
  orElse: () => const _StatusOption('', 'Unknown', 'Choose an account status.', Icons.help_outline),
);

String accountStatusLabel(String value) => _status(value).label;
String accountStatusDescription(String value) => _status(value).description;

class AccountStatusBadge extends StatelessWidget {
  const AccountStatusBadge(this.status, {super.key});
  final String status;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final option = _status(status);
    final ink = option.ink(theme.colorScheme);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: ink.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(option.icon, color: ink, size: 14),
        const SizedBox(width: 5),
        Text(option.label, style: theme.textTheme.labelSmall?.copyWith(
          color: ink, fontWeight: FontWeight.w700)),
      ]),
    );
  }
}

/// Returns a status only after the owner selects a different value and
/// continues. The caller still performs the existing confirmation and RPC.
class AccountStatusDialog extends StatefulWidget {
  const AccountStatusDialog({
    super.key,
    required this.name,
    required this.username,
    required this.currentStatus,
  });
  final String name, username, currentStatus;

  @override
  State<AccountStatusDialog> createState() => _AccountStatusDialogState();
}

class _AccountStatusDialogState extends State<AccountStatusDialog> {
  late String? _selected = _statuses.any((s) => s.value == widget.currentStatus)
      ? widget.currentStatus : null;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return CueDialog(
      title: const Text('Manage account access'),
      subtitle: '${widget.name} · @${widget.username}',
      icon: Icons.admin_panel_settings_outlined,
      scrollable: true,
      content: SizedBox(width: 460, child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(spacing: 10, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text('Current status', style: theme.textTheme.titleSmall),
            AccountStatusBadge(widget.currentStatus),
          ]),
          const SizedBox(height: 16),
          Text('Choose a new status', style: theme.textTheme.titleMedium),
          const SizedBox(height: 10),
          for (final option in _statuses) ...[
            _option(context, option),
            const SizedBox(height: 8),
          ],
        ],
      )),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton.icon(
          onPressed: _selected == null || _selected == widget.currentStatus
              ? null : () => Navigator.pop(context, _selected),
          icon: const Icon(Icons.arrow_forward, size: 18),
          label: const Text('Continue'),
        ),
      ],
    );
  }

  Widget _option(BuildContext context, _StatusOption option) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final active = _selected == option.value;
    final ink = option.ink(colors);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: BorderSide(color: active ? colors.primary : colors.outlineVariant,
        width: active ? 1.6 : 1),
    );
    return Semantics(
      selected: active, button: true,
      child: Material(
        color: active ? colors.primaryContainer.withValues(alpha: .6) : colors.surface,
        shape: shape, clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('account-status-${option.value}'),
          onTap: () => setState(() => _selected = option.value),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              Container(
                width: 40, height: 40,
                decoration: BoxDecoration(color: ink.withValues(alpha: .12),
                  borderRadius: BorderRadius.circular(10)),
                child: Icon(option.icon, color: ink, size: 23),
              ),
              const SizedBox(width: 12),
              Expanded(child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(option.label, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text(option.description, style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
                ],
              )),
              const SizedBox(width: 8),
              Icon(active ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                color: active ? colors.primary : colors.onSurfaceVariant, size: 20),
            ]),
          ),
        ),
      ),
    );
  }
}
