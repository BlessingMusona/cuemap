import 'package:flutter/material.dart';

import 'cuemap_design.dart';

/// Read-only planning overview. The portal owns data and access checks.
class HomeDashboard extends StatelessWidget {
  const HomeDashboard({
    super.key,
    required this.heading,
    required this.nextService,
    required this.agenda,
    required this.calendar,
    required this.teams,
    this.attention,
    this.status,
  });

  final Widget heading;
  final Widget nextService, agenda, calendar, teams;
  final Widget? attention, status;

  @override
  Widget build(BuildContext context) => WorkspacePage(
    maxWidth: 1480,
    physics: const AlwaysScrollableScrollPhysics(),
    children: [
      if (status != null) ...[status!, const SizedBox(height: 12)],
      heading,
      const SizedBox(height: 18),
      Builder(builder: (context) {
        final planning = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          nextService,
          const SizedBox(height: 18),
          agenda,
          if (attention != null) ...[
            const SizedBox(height: 18),
            attention!,
          ],
        ]);
        final coordination = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          calendar,
          const SizedBox(height: 18),
          teams,
        ]);
        return WorkspaceSplit(primary: planning, secondary: coordination);
      }),
    ],
  );
}

class DashboardCalendarService {
  const DashboardCalendarService({
    required this.name,
    required this.team,
    required this.date,
    required this.onOpen,
  });
  final String name, team;
  final DateTime date;
  final VoidCallback? onOpen;
}

DateTime _day(DateTime date) => DateTime(date.year, date.month, date.day);
DateTime _month(DateTime date) => DateTime(date.year, date.month);

/// A small month preview of the actual upcoming service records already
/// available to the user. It is not a history or a separate calendar database.
class DashboardCalendar extends StatefulWidget {
  const DashboardCalendar({
    super.key,
    required this.today,
    required this.services,
    required this.onOpenCalendar,
  });
  final DateTime today;
  final List<DashboardCalendarService> services;
  final VoidCallback? onOpenCalendar;

  @override
  State<DashboardCalendar> createState() => _DashboardCalendarState();
}

class _DashboardCalendarState extends State<DashboardCalendar> {
  late DateTime month;
  late DateTime selected;

  @override
  void initState() {
    super.initState();
    selected = _day(widget.services.isEmpty ? widget.today : widget.services.first.date);
    month = _month(selected);
  }

  List<DashboardCalendarService> _forDay(DateTime day) =>
      widget.services.where((service) => _day(service.date) == day).toList();

  void _move(int direction) {
    setState(() {
      month = DateTime(month.year, month.month + direction);
      final candidates = widget.services.where((s) => _month(s.date) == month);
      selected = candidates.isNotEmpty ? _day(candidates.first.date) : month;
    });
  }

  @override
  Widget build(BuildContext context) {
    final local = MaterialLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final weekStart = local.firstDayOfWeekIndex;
    final firstOffset = (month.weekday % 7 - weekStart + 7) % 7;
    final lastDay = DateTime(month.year, month.month + 1, 0).day;
    final weeks = (firstOffset + lastDay + 6) ~/ 7;
    final services = _forDay(selected);

    Widget dayCell(int index) {
      final number = index - firstOffset + 1;
      if (number < 1 || number > lastDay) return const SizedBox(height: 39);
      final date = DateTime(month.year, month.month, number);
      final count = _forDay(date).length;
      final active = date == selected;
      final isToday = date == _day(widget.today);
      final fg = active ? colors.onPrimary : colors.onSurface;
      return Padding(
        padding: const EdgeInsets.all(2),
        child: Semantics(
          button: true,
          selected: active,
          label: '${local.formatFullDate(date)}, $count upcoming services',
          excludeSemantics: true,
          child: Material(
            color: active ? colors.primary : count > 0 ? colors.primaryContainer : Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(7),
              side: isToday && !active ? BorderSide(color: colors.primary) : BorderSide.none,
            ),
            child: InkWell(
              onTap: () => setState(() => selected = date),
              borderRadius: BorderRadius.circular(7),
              child: SizedBox(height: 35, child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Text('$number', style: theme.textTheme.bodyMedium?.copyWith(color: active ? fg : count > 0 ? colors.onPrimaryContainer : fg, fontWeight: count > 0 ? FontWeight.w700 : FontWeight.w400)),
                if (count > 0)
                  Container(width: 4, height: 4, decoration: BoxDecoration(color: active ? fg : colors.primary, shape: BoxShape.circle)),
              ])),
            ),
          ),
        ),
      );
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      WorkspaceHeading('Service calendar', action: TextButton.icon(
        onPressed: widget.onOpenCalendar,
        icon: const Icon(Icons.calendar_month_outlined, size: 18),
        label: const Text('Full calendar'),
      )),
      const SizedBox(height: 10),
      WorkspacePanel(padding: const EdgeInsets.all(12), child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Expanded(child: Text(local.formatMonthYear(month), style: theme.textTheme.titleMedium, maxLines: 2, overflow: TextOverflow.ellipsis)),
            IconButton(tooltip: 'Go to current month', onPressed: () => setState(() {
              selected = _day(widget.today);
              month = _month(selected);
            }), icon: const Icon(Icons.today_outlined)),
            IconButton(tooltip: 'Previous month', onPressed: () => _move(-1), icon: const Icon(Icons.chevron_left)),
            IconButton(tooltip: 'Next month', onPressed: () => _move(1), icon: const Icon(Icons.chevron_right)),
          ]),
          const SizedBox(height: 6),
          Row(children: [
            for (var i = 0; i < 7; i++)
              Expanded(child: Center(child: Text(local.narrowWeekdays[(weekStart + i) % 7], style: theme.textTheme.labelMedium?.copyWith(color: colors.onSurfaceVariant)))),
          ]),
          const SizedBox(height: 6),
          for (var row = 0; row < weeks; row++)
            Row(children: [
              for (var i = 0; i < 7; i++) Expanded(child: dayCell(row * 7 + i)),
            ]),
          const Divider(height: 24),
          Text(local.formatFullDate(selected), style: theme.textTheme.labelLarge),
          const SizedBox(height: 8),
          if (services.isEmpty)
            Text('No upcoming services on this date.', style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant))
          else
            for (final service in services)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.event_available_outlined, color: colors.primary),
                title: Text(service.name, maxLines: 2, overflow: TextOverflow.ellipsis),
                subtitle: Text(service.team, maxLines: 1, overflow: TextOverflow.ellipsis),
                trailing: const Icon(Icons.chevron_right, size: 18),
                onTap: service.onOpen,
              ),
        ],
      )),
    ]);
  }
}
