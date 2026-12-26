import 'package:flutter/material.dart';

import 'cuemap_design.dart';
import 'schedule_data.dart';
import 'service_plan.dart' show calendarDay;

/// Personal appointments come only from the current member's visible team
/// assignments. Service dates are date-only; no service times are invented.
class PersonalSchedule extends StatefulWidget {
  const PersonalSchedule({
    super.key, required this.data, required this.now,
    required this.onOpenService, required this.onResponse,
  });
  final ScheduleData data;
  final DateTime now;
  final ValueChanged<String> onOpenService;
  final void Function(ScheduleAssignment, String) onResponse;

  @override
  State<PersonalSchedule> createState() => _PersonalScheduleState();
}

class _PersonalScheduleState extends State<PersonalSchedule> {
  late DateTime _month = DateTime(widget.now.year, widget.now.month);
  DateTime? _filter;
  bool _calendarOpen = false;

  void _moveMonth(int offset) => setState(() {
    _month = DateTime(_month.year, _month.month + offset);
  });

  void _selectDay(DateTime day) => setState(() {
    _filter = _filter == day ? null : day;
  });

  void _today() => setState(() {
    _month = DateTime(widget.now.year, widget.now.month);
    _filter = null;
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final all = widget.data.forMember(widget.data.userId, past: false, now: widget.now);
    final visible = all.where((a) =>
      _filter == null || widget.data.service(a.serviceId)?.date == _filter).toList();
    final groups = <(String, List<ScheduleAssignment>)>[
      ('Awaiting response', visible.where((a) => a.status == 'pending').toList()),
      ('Scheduled', visible.where((a) => a.status == 'accepted' || a.isConfirmed).toList()),
      ('Declined', visible.where((a) => a.status == 'declined').toList()),
      ('Other invitations', visible.where((a) =>
        !['pending', 'accepted', 'confirmed', 'declined'].contains(a.status)).toList()),
    ];
    final local = MaterialLocalizations.of(context);
    final heading = WorkspaceHeading(
      _filter == null ? 'My upcoming assignments' : local.formatFullDate(_filter!),
      action: _filter == null ? null : TextButton(
        onPressed: () => setState(() => _filter = null), child: const Text('Show all')),
    );
    final content = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      heading,
      const SizedBox(height: 10),
      if (visible.isEmpty)
        WorkspacePanel(child: Row(children: [
          const WorkspaceGlyph(Icons.event_available_outlined),
          const SizedBox(width: 12),
          Expanded(child: Text(_filter == null
            ? 'No upcoming assignments for you on this team.'
            : 'No assignments for you on this date.',
            style: theme.textTheme.bodyMedium)),
        ]))
      else
        for (final group in groups)
          if (group.$2.isNotEmpty) ...[
            Padding(padding: const EdgeInsets.fromLTRB(0, 6, 0, 9), child: Row(children: [
              Text(group.$1, style: theme.textTheme.titleMedium),
              const SizedBox(width: 10),
              const Expanded(child: Divider()),
            ])),
            WorkspacePanel(padding: const EdgeInsets.all(0), child: Column(children: [
              for (var i = 0; i < group.$2.length; i++) ...[
                if (i != 0) const Divider(height: 1, indent: 12, endIndent: 12),
                _AssignmentRow(
                  key: ValueKey('personal-assignment-${group.$2[i].id}'),
                  assignment: group.$2[i],
                  service: widget.data.service(group.$2[i].serviceId),
                  onOpen: () => widget.onOpenService(group.$2[i].serviceId),
                  onRespond: (value) => widget.onResponse(group.$2[i], value),
                ),
              ],
            ])),
            const SizedBox(height: 18),
          ],
    ]);
    final calendar = _AssignmentCalendar(
      month: _month, today: calendarDay(widget.now), selected: _filter,
      dates: all.map((a) => widget.data.service(a.serviceId)?.date).whereType<DateTime>().toSet(),
      onPrevious: () => _moveMonth(-1), onNext: () => _moveMonth(1),
      onToday: _today, onSelected: _selectDay,
    );
    return LayoutBuilder(builder: (context, box) {
      if (box.maxWidth >= 760) {
        return WorkspaceSplit(primary: content, secondary: calendar, sidebarMaximum: 355);
      }
      // Touch-first: show assignments immediately rather than requiring a
      // musician to scroll past a large calendar on a phone.
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        WorkspacePanel(padding: EdgeInsets.zero, child: ListTile(
          key: const ValueKey('personal-calendar-toggle'),
          leading: const Icon(Icons.calendar_month_outlined),
          title: Text(_filter == null ? 'Calendar' : local.formatShortDate(_filter!)),
          trailing: Icon(_calendarOpen ? Icons.expand_less : Icons.expand_more),
          onTap: () => setState(() => _calendarOpen = !_calendarOpen),
        )),
        if (_calendarOpen) ...[const SizedBox(height: 9), calendar],
        const SizedBox(height: 18), content,
      ]);
    });
  }
}

class _AssignmentRow extends StatelessWidget {
  const _AssignmentRow({super.key, required this.assignment,
    required this.service, required this.onOpen, required this.onRespond});
  final ScheduleAssignment assignment;
  final ScheduleService? service;
  final VoidCallback onOpen;
  final ValueChanged<String> onRespond;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final date = service?.date;
    final local = MaterialLocalizations.of(context);
    final positive = assignment.status == 'accepted' || assignment.isConfirmed;
    final negative = assignment.status == 'declined';
    final ink = positive
        ? (theme.brightness == Brightness.dark ? const Color(0xffa3dcb8) : const Color(0xff276c45))
        : negative ? colors.error : colors.primary;
    final icon = positive ? Icons.check_circle_outline
        : negative ? Icons.cancel_outlined : Icons.schedule_outlined;
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: service == null ? null : onOpen,
            child: Padding(padding: const EdgeInsets.all(8), child: Row(
              crossAxisAlignment: CrossAxisAlignment.center, children: [
                Container(
                  width: 48, padding: const EdgeInsets.symmetric(vertical: 7),
                  decoration: BoxDecoration(color: colors.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(7)),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(date == null ? '—' : '${date.day}',
                      style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
                    Text(date == null ? '' : const ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'][date.month - 1],
                      style: theme.textTheme.labelSmall?.copyWith(color: colors.onSurfaceVariant)),
                  ]),
                ),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(service?.name ?? 'Service', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 3),
                  Text('${assignment.role} · ${date == null ? 'Date unavailable' : local.formatShortDate(date)}',
                    style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
                  const SizedBox(height: 6),
                  Row(children: [
                    Icon(icon, size: 16, color: ink), const SizedBox(width: 5),
                    Flexible(child: Text(scheduleStatus(assignment.status),
                      style: theme.textTheme.labelMedium?.copyWith(color: ink, fontWeight: FontWeight.w700))),
                  ]),
                ])),
                if (service != null)
                  Icon(Icons.chevron_right, color: colors.onSurfaceVariant, size: 20),
              ],
            )),
          ),
        ),
        if (assignment.status == 'pending')
          Padding(padding: const EdgeInsets.fromLTRB(0, 2, 5, 4), child: Wrap(
            alignment: WrapAlignment.end, spacing: 7, runSpacing: 6, children: [
              OutlinedButton(onPressed: () => onRespond('declined'), child: const Text('Decline')),
              FilledButton.icon(onPressed: () => onRespond('accepted'),
                icon: const Icon(Icons.check, size: 18), label: const Text('Accept')),
            ],
          )),
      ]),
    );
  }
}

class _AssignmentCalendar extends StatelessWidget {
  const _AssignmentCalendar({
    required this.month, required this.today, required this.selected,
    required this.dates, required this.onPrevious, required this.onNext,
    required this.onToday, required this.onSelected,
  });
  final DateTime month, today;
  final DateTime? selected;
  final Set<DateTime> dates;
  final VoidCallback onPrevious, onNext, onToday;
  final ValueChanged<DateTime> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final local = MaterialLocalizations.of(context);
    final firstWeekday = local.firstDayOfWeekIndex;
    final offset = (month.weekday % 7 - firstWeekday + 7) % 7;
    final days = DateTime(month.year, month.month + 1, 0).day;
    final weeks = (offset + days + 6) ~/ 7;
    return WorkspacePanel(padding: const EdgeInsets.all(12), child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text(local.formatMonthYear(month), style: theme.textTheme.titleMedium)),
          IconButton(tooltip: 'Previous schedule month', onPressed: onPrevious,
            icon: const Icon(Icons.chevron_left, size: 20)),
          IconButton(tooltip: 'Next schedule month', onPressed: onNext,
            icon: const Icon(Icons.chevron_right, size: 20)),
        ]),
        Row(children: [
          for (var i = 0; i < 7; i++)
            Expanded(child: Center(child: Text(local.narrowWeekdays[(firstWeekday + i) % 7],
              style: theme.textTheme.labelSmall?.copyWith(color: colors.onSurfaceVariant)))),
        ]),
        const SizedBox(height: 5),
        for (var week = 0; week < weeks; week++)
          Row(children: [
            for (var weekday = 0; weekday < 7; weekday++)
              Expanded(child: _day(context, week * 7 + weekday - offset + 1, days, colors)),
          ]),
        const Divider(height: 16),
        Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 6, height: 6,
              decoration: BoxDecoration(color: colors.primary, shape: BoxShape.circle)),
            const SizedBox(width: 6), Text('Assigned service', style: theme.textTheme.labelSmall),
          ]),
          TextButton(onPressed: onToday, child: const Text('Today')),
        ]),
      ],
    ));
  }

  Widget _day(BuildContext context, int number, int days, ColorScheme colors) {
    if (number < 1 || number > days) return const SizedBox(height: 43);
    final date = DateTime(month.year, month.month, number);
    final assigned = dates.contains(date);
    final active = selected == date;
    final foreground = active ? colors.onPrimary : colors.onSurface;
    return Padding(padding: const EdgeInsets.all(1), child: Semantics(
      selected: active, button: true, excludeSemantics: true,
      label: '${MaterialLocalizations.of(context).formatFullDate(date)}${assigned ? ', assigned service' : ''}',
      child: Material(
        color: active ? colors.primary : assigned ? colors.primaryContainer.withValues(alpha: .6) : Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6),
          side: date == today && !active ? BorderSide(color: colors.primary) : BorderSide.none),
        child: InkWell(
          key: ValueKey('schedule-day-${date.year}-${date.month}-${date.day}'),
          onTap: () => onSelected(date),
          borderRadius: BorderRadius.circular(6),
          child: SizedBox(height: 41, child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text('$number', style: TextStyle(color: foreground,
              fontWeight: assigned || active ? FontWeight.w700 : FontWeight.w400)),
            if (assigned) Container(width: 4, height: 4,
              decoration: BoxDecoration(color: active ? foreground : colors.primary, shape: BoxShape.circle)),
          ])),
        ),
      ),
    ));
  }
}
