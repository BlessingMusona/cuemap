import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'cuemap_design.dart';
import 'schedule_data.dart';
import 'service_plan.dart' show calendarDay;

/// The active team's service records, as already authorized by Supabase.
class HomeService {
  const HomeService({
    required this.id,
    required this.name,
    required this.date,
  });

  final String id, name;
  final DateTime? date;
}

/// One assignment per role, preserving the real invitation status.
class HomeAssignment {
  const HomeAssignment(this.service, this.assignment);
  final HomeService service;
  final ScheduleAssignment assignment;
}

List<HomeService> upcomingHomeServices(List<HomeService> services, DateTime now) {
  final today = calendarDay(now);
  return services.where((service) =>
    service.date != null && !calendarDay(service.date!).isBefore(today)).toList()
    ..sort((a, b) {
      final date = a.date!.compareTo(b.date!);
      return date == 0 ? a.id.compareTo(b.id) : date;
    });
}

List<HomeAssignment> upcomingHomeAssignments({
  required List<HomeService> services,
  required List<ScheduleAssignment> assignments,
  required String userId,
  required DateTime now,
}) {
  final byService = {for (final service in upcomingHomeServices(services, now))
    service.id: service};
  final rows = [
    for (final assignment in assignments)
      if (assignment.userId == userId && byService.containsKey(assignment.serviceId))
        HomeAssignment(byService[assignment.serviceId]!, assignment),
  ];
  rows.sort((a, b) {
    final date = a.service.date!.compareTo(b.service.date!);
    if (date != 0) return date;
    final service = a.service.id.compareTo(b.service.id);
    return service == 0 ? a.assignment.role.compareTo(b.assignment.role) : service;
  });
  return rows;
}

/// Group the already sorted personal appointments by calendar month.
Map<DateTime, List<HomeAssignment>> groupHomeAssignments(
  Iterable<HomeAssignment> assignments,
) {
  final months = <DateTime, List<HomeAssignment>>{};
  for (final row in assignments) {
    final date = row.service.date!;
    final month = DateTime(date.year, date.month);
    months.putIfAbsent(month, () => []).add(row);
  }
  return months;
}

/// The home screen is a personal assignments feed, not a second service
/// planner. All service management remains under the Services destination.
class HomeSchedule extends StatelessWidget {
  const HomeSchedule({
    super.key,
    required this.now,
    required this.userId,
    required this.services,
    required this.assignments,
    required this.onOpenAssignment,
    required this.onCalendar,
    required this.onMySchedule,
    required this.onRetry,
    this.assignmentsUnavailable = false,
    this.refreshing = false,
  });

  final DateTime now;
  final String userId;
  final List<HomeService> services;
  final List<ScheduleAssignment> assignments;
  final ValueChanged<String> onOpenAssignment;
  final VoidCallback onCalendar, onMySchedule, onRetry;
  final bool assignmentsUnavailable, refreshing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final months = groupHomeAssignments(upcomingHomeAssignments(
      services: services, assignments: assignments,
      userId: userId, now: now,
    ));

    return ColoredBox(
      color: MediaQuery.sizeOf(context).width < 600 && !WorkspaceShellScope.hasDesktopSidebar(context)
          ? theme.scaffoldBackgroundColor : colors.surface,
      child: LayoutBuilder(builder: (context, box) {
        // Measure the available content area, after the desktop sidebar.
        // Large accessibility text uses the same stacked layout as phones.
        final wide = box.maxWidth >= 760 &&
            MediaQuery.textScalerOf(context).scale(14) <= 19;
        final phone = box.maxWidth < 600 && !WorkspaceShellScope.hasDesktopSidebar(context);
        final actions = Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
          OutlinedButton.icon(
            key: const ValueKey('home-calendar'),
            onPressed: onCalendar,
            icon: const Icon(Icons.calendar_today_outlined, size: 17),
            label: const Text('Calendar'),
          ),
          TextButton(
            key: const ValueKey('home-manage-schedule'),
            onPressed: onMySchedule,
            child: Text(phone ? 'My schedule' : 'Manage schedule'),
          ),
        ]);
        return WorkspacePage(
          maxWidth: 1260,
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            if (refreshing) const LinearProgressIndicator(),
            if (phone) ...[
              Text('My assignments', style: theme.textTheme.headlineMedium),
              const SizedBox(height: 4),
              Text(MaterialLocalizations.of(context).formatFullDate(now),
                style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
              const SizedBox(height: 10),
              actions,
              const SizedBox(height: 20),
            ] else ...[
              WorkspaceHeading('My assignments', large: true, action: actions),
              const SizedBox(height: 26),
            ],
            if (assignmentsUnavailable)
              _EmptySchedule(
                message: 'Could not load your assignments.',
                action: TextButton(onPressed: onRetry, child: const Text('Retry')),
              )
            else if (months.isEmpty)
              const _EmptySchedule(
                message: 'No upcoming assignments for you on this team.',
              )
            else
              for (final month in months.entries) ...[
                _MonthAssignments(
                  month: month.key,
                  assignments: month.value,
                  wide: wide,
                  compact: phone,
                  onOpen: onOpenAssignment,
                ),
                SizedBox(height: phone ? 20 : 26),
              ],
          ],
        );
      }),
    );
  }
}

class _EmptySchedule extends StatelessWidget {
  const _EmptySchedule({required this.message, this.action});
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 4),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(message, style: Theme.of(context).textTheme.bodyMedium?.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant)),
      if (action != null) action!,
    ]),
  );
}

class _MonthAssignments extends StatelessWidget {
  const _MonthAssignments({
    required this.month,
    required this.assignments,
    required this.wide,
    required this.compact,
    required this.onOpen,
  });

  final DateTime month;
  final List<HomeAssignment> assignments;
  final bool wide, compact;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(MaterialLocalizations.of(context).formatMonthYear(month),
          key: ValueKey('home-month-${month.year}-${month.month}'),
          style: theme.textTheme.titleMedium),
        const SizedBox(height: 10),
        // One quiet outline per month, never a card around every assignment.
        Material(
          color: colors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(color: colors.outlineVariant),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(children: [
            if (wide) ...[
              const _AssignmentTableHeader(),
              const Divider(height: 1),
            ],
            for (var index = 0; index < assignments.length; index++) ...[
              if (index > 0) const Divider(height: 1),
              _AssignmentRow(
                key: ValueKey('home-assignment-${assignments[index].assignment.id}'),
                row: assignments[index],
                wide: wide,
                compact: compact,
                onTap: () => onOpen(assignments[index].service.id),
              ),
            ],
          ]),
        ),
      ],
    );
  }
}

/// Give headers and rows identical column widths. Role is a real column
/// rather than secondary text hidden beneath the service name.
class _AssignmentColumns extends StatelessWidget {
  const _AssignmentColumns({
    required this.date, required this.service, required this.role,
    required this.status, required this.trailing,
  });
  final Widget date, service, role, status, trailing;

  @override
  Widget build(BuildContext context) => Row(children: [
    Expanded(flex: 2, child: date),
    const SizedBox(width: 12),
    Expanded(flex: 4, child: service),
    const SizedBox(width: 12),
    Expanded(flex: 3, child: role),
    const SizedBox(width: 12),
    Expanded(flex: 3, child: status),
    SizedBox(width: 24, child: trailing),
  ]);
}

class _AssignmentTableHeader extends StatelessWidget {
  const _AssignmentTableHeader();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final style = Theme.of(context).textTheme.labelMedium?.copyWith(
      color: colors.onSurfaceVariant, fontWeight: FontWeight.w600);
    return Container(
      color: colors.onSurface.withValues(alpha: .035),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      child: _AssignmentColumns(
        date: Text('Date', style: style),
        service: Text('Service', style: style),
        role: Text('Role', style: style),
        status: Text('Status', style: style),
        trailing: const SizedBox.shrink(),
      ),
    );
  }
}

class _AssignmentRow extends StatelessWidget {
  const _AssignmentRow({
    super.key, required this.row, required this.wide, required this.compact, required this.onTap,
  });

  final HomeAssignment row;
  final bool wide, compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final date = row.service.date!;
    final muted = theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant);

    final dateCell = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(date.day.toString().padLeft(2, '0'),
          style: theme.textTheme.headlineSmall?.copyWith(
            fontSize: 23, fontWeight: FontWeight.w600, height: 1.15,
          )),
        const SizedBox(height: 3),
        Text(DateFormat('EEE').format(date), style: muted),
      ],
    );
    final service = Text(row.service.name, style: theme.textTheme.titleMedium);
    final role = Text(row.assignment.role,
      style: theme.textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant));
    final status = _AssignmentStatus(assignment: row.assignment, compact: compact);
    final trailing = Icon(Icons.chevron_right_rounded, size: 20,
      color: colors.onSurfaceVariant);
    return InkWell(
      onTap: onTap,
      hoverColor: colors.primary.withValues(alpha: .045),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: wide ? 18 : 14, vertical: compact ? 10 : 16),
        child: wide
          ? _AssignmentColumns(date: dateCell, service: service, role: role,
              status: status, trailing: trailing)
          : Row(children: [
              SizedBox(width: 52, child: dateCell),
              const SizedBox(width: 12),
              Expanded(child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  service,
                  const SizedBox(height: 3),
                  if (compact)
                    Wrap(
                      spacing: 10,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [role, status],
                    )
                  else ...[
                    role,
                    const SizedBox(height: 8),
                    status,
                  ],
                ],
              )),
              const SizedBox(width: 7),
              trailing,
            ]),
      ),
    );
  }
}

class _AssignmentStatus extends StatelessWidget {
  const _AssignmentStatus({required this.assignment, required this.compact});
  final ScheduleAssignment assignment;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final positive = assignment.status == 'accepted' || assignment.isConfirmed;
    final declined = assignment.status == 'declined';
    final color = positive
      ? (theme.brightness == Brightness.dark ? const Color(0xffa3dcb8) : const Color(0xff276c45))
      : declined ? colors.error : colors.primary;
    final label = assignment.isConfirmed ? 'Confirmed'
      : assignment.status == 'pending' ? 'Awaiting response'
      : scheduleStatus(assignment.status);
    final badge = Container(
        padding: compact ? EdgeInsets.zero : const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: compact ? Colors.transparent : color.withValues(alpha: .09),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(positive ? Icons.check_circle_outline : declined
            ? Icons.cancel_outlined : Icons.schedule, size: 14, color: color),
          const SizedBox(width: 5),
          Flexible(child: Text(label, style: theme.textTheme.labelMedium?.copyWith(
            color: color, fontWeight: FontWeight.w600))),
        ]),
      );
    return compact ? badge : Align(
      alignment: AlignmentDirectional.centerStart,
      child: badge,
    );
  }
}
