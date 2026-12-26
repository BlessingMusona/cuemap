import 'package:flutter/material.dart';

import 'cuemap_design.dart';
import 'schedule_data.dart';

/// Pure presentation over the scheduling repository's existing records.
class SchedulingInbox extends StatelessWidget {
  const SchedulingInbox({super.key, required this.data, required this.now,
    required this.onOpenService, required this.onMarkAllRead});
  final ScheduleData data;
  final DateTime now;
  final ValueChanged<String> onOpenService;
  final VoidCallback onMarkAllRead;

  String _date(BuildContext context, DateTime? date) => date == null
      ? 'Date unavailable' : MaterialLocalizations.of(context).formatFullDate(date);

  String _time(BuildContext context, String value) {
    final parts = value.split(':');
    return TimeOfDay(
      hour: (int.tryParse(parts.first) ?? 18).clamp(0, 23).toInt(),
      minute: (parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0).clamp(0, 59).toInt(),
    ).format(context);
  }

  IconData _notificationIcon(String kind) => switch (kind) {
    'assignment' => Icons.mail_outline,
    'confirmed' => Icons.event_available_outlined,
    'assignment_removed' => Icons.event_busy_outlined,
    'rehearsal_change' => Icons.schedule_outlined,
    'service_change' => Icons.event_note_outlined,
    _ => Icons.notifications_none,
  };

  Widget _empty(BuildContext context, IconData icon, String title, String description) {
    final theme = Theme.of(context);
    return WorkspacePanel(padding: const EdgeInsets.all(20), child: Row(
      crossAxisAlignment: CrossAxisAlignment.center, children: [
        WorkspaceGlyph(icon),
        const SizedBox(width: 14),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: theme.textTheme.titleMedium),
          const SizedBox(height: 5),
          Text(description, style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        ])),
      ],
    ));
  }

  Widget _group(List<Widget> rows) => WorkspacePanel(
    padding: const EdgeInsets.all(5),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (var i = 0; i < rows.length; i++) ...[
        if (i > 0) const Divider(height: 1, indent: 12, endIndent: 12),
        rows[i],
      ],
    ]),
  );

  @override
  Widget build(BuildContext context) {
    final assignments = data.reminders(now);
    final rehearsals = data.rehearsalReminders(now);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const WorkspaceHeading('Coming up in the next 3 days'),
      const SizedBox(height: 12),
      if (assignments.isEmpty && rehearsals.isEmpty)
        _empty(context, Icons.event_available_outlined, 'Nothing scheduled for you',
          'Your upcoming personal assignments and rehearsals will appear here.')
      else
        _group([
          for (final a in assignments)
            _InboxRow(
              icon: Icons.event_available_outlined,
              title: data.service(a.serviceId)?.name ?? 'Service',
              detail: '${a.role} · ${scheduleStatus(a.status)}',
              date: _date(context, data.service(a.serviceId)?.date),
              onTap: () => onOpenService(a.serviceId),
            ),
          for (final r in rehearsals)
            _InboxRow(
              icon: Icons.schedule_outlined,
              title: r.name,
              detail: '${data.service(r.serviceId)?.name ?? 'Service'}${r.location.isEmpty ? '' : ' · ${r.location}'}',
              date: '${_date(context, r.date)} · ${_time(context, r.time)}',
              onTap: () => onOpenService(r.serviceId),
            ),
        ]),
      const SizedBox(height: 28),
      WorkspaceHeading('Recent notifications',
        subtitle: data.notifications.isEmpty ? null
          : data.unread == 0 ? 'All read · latest 100' : '${data.unread} unread · latest 100',
        action: data.unread == 0 ? null : OutlinedButton.icon(
          icon: const Icon(Icons.done_all, size: 18),
          onPressed: onMarkAllRead,
          label: const Text('Mark all read'),
        )),
      const SizedBox(height: 12),
      if (data.notifications.isEmpty)
        _empty(context, Icons.notifications_none, 'No notifications',
          'New invitations and service changes will appear here.')
      else
        _group([
          for (final n in data.notifications)
            _InboxRow(
              key: ValueKey('schedule-notification-${n.id}'),
              icon: _notificationIcon(n.kind),
              title: n.title,
              detail: n.detail,
              date: n.createdAt == null ? null : _date(context, n.createdAt),
              unread: !n.isRead,
              onTap: data.service(n.serviceId) == null ? null : () => onOpenService(n.serviceId),
            ),
        ]),
    ]);
  }
}

class _InboxRow extends StatelessWidget {
  const _InboxRow({super.key, required this.icon, required this.title,
    required this.detail, this.date, this.unread = false, this.onTap});
  final IconData icon;
  final String title, detail;
  final String? date;
  final bool unread;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Semantics(
      button: onTap != null,
      child: Material(
        color: unread ? colors.primaryContainer.withValues(alpha: .35) : colors.surface,
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: const EdgeInsets.all(14), child: Row(
            crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                width: 44, height: 44,
                decoration: BoxDecoration(
                  color: unread ? colors.primaryContainer : colors.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon, size: 22,
                  color: unread ? colors.onPrimaryContainer : colors.onSurfaceVariant),
              ),
              const SizedBox(width: 14),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  Text(title, style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: unread ? FontWeight.w700 : FontWeight.w600)),
                  if (unread)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: colors.primaryContainer, borderRadius: BorderRadius.circular(6)),
                      child: Text('Unread', style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.onPrimaryContainer, fontWeight: FontWeight.w700)),
                    ),
                ]),
                if (detail.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Text(detail, style: theme.textTheme.bodyMedium),
                ],
                if (date != null) ...[
                  const SizedBox(height: 8),
                  Text(date!, style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
                ],
              ])),
              if (onTap != null) ...[
                const SizedBox(width: 8),
                Padding(padding: const EdgeInsets.only(top: 10),
                  child: Icon(Icons.chevron_right, size: 20, color: colors.onSurfaceVariant)),
              ],
            ],
          )),
        ),
      ),
    );
  }
}
