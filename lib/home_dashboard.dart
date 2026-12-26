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
    this.mobile,
    this.desktop,
  });

  final Widget heading;
  final Widget nextService, agenda, calendar, teams;
  final Widget? attention, status, mobile, desktop;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
    if (mobile != null && box.maxWidth < 690) return mobile!;
    if (desktop != null) return desktop!;
    return WorkspacePage(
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
  });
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
      _DashboardPanel(child: Padding(padding: const EdgeInsets.all(14), child: Column(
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
      ))),
    ]);
  }
}

/// The phone dashboard receives the same authorized service records and
/// navigation callbacks as the desktop dashboard. No separate data store.
class DashboardServiceSummary {
  const DashboardServiceSummary({
    required this.name,
    required this.date,
    required this.songCount,
    required this.onOpen,
    this.onSchedule,
    this.onFlow,
  });

  final String name;
  final DateTime? date;
  final int songCount;
  final VoidCallback? onOpen, onSchedule, onFlow;
}

/// Touch-first home, rather than the desktop dashboard stacked vertically.
class MobileHomeDashboard extends StatelessWidget {
  const MobileHomeDashboard({
    super.key,
    required this.firstName,
    required this.today,
    required this.services,
    required this.onAllServices,
    required this.onMySchedule,
    required this.onCalendar,
    required this.onOpenSetlists,
    this.onCreate,
    this.onReviewSetlist,
    this.needsSetlist = 0,
    this.status,
  });

  final String firstName;
  final DateTime today;
  final List<DashboardServiceSummary> services;
  final VoidCallback? onAllServices, onMySchedule, onCalendar, onOpenSetlists;
  final VoidCallback? onCreate, onReviewSetlist;
  final int needsSetlist;
  final Widget? status;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final text = theme.textTheme;
    final local = MaterialLocalizations.of(context);
    final upcoming = services.skip(1).take(3).toList();
    return SafeArea(
      top: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: ListView(
            key: const ValueKey('mobile-home-scroll'),
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(18, 19, 18, 24),
            children: [
              if (status != null) ...[status!, const SizedBox(height: 12)],
              // The active team is already shown in the integrated toolbar.
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(local.formatFullDate(today),
                    style: text.labelMedium?.copyWith(color: colors.onSurfaceVariant)),
                  const SizedBox(height: 5),
                  Text(firstName.trim().isEmpty ? 'Your workspace' : 'Hi, $firstName',
                    style: text.headlineMedium?.copyWith(fontSize: 29, letterSpacing: -1)),
                ])),
                if (onCreate != null) ...[
                  const SizedBox(width: 6),
                  Tooltip(message: 'New service', child: OutlinedButton.icon(
                    key: const ValueKey('mobile-home-new-service'),
                    onPressed: onCreate,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 11),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    icon: const Icon(Icons.add, size: 19),
                    label: const Text('New'),
                  )),
                ],
              ]),
              const SizedBox(height: 20),
              if (services.isNotEmpty)
                _NextServiceCard(service: services.first, today: today)
              else
                _DashboardPanel(child: Padding(
                  padding: const EdgeInsets.all(19),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const WorkspaceGlyph(Icons.event_outlined),
                    const SizedBox(height: 12),
                    Text('No upcoming services', style: text.titleLarge),
                    const SizedBox(height: 5),
                    Text('Your next planned gathering will appear here.',
                      style: text.bodyMedium?.copyWith(color: colors.onSurfaceVariant)),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: onCreate ?? onOpenSetlists,
                      icon: Icon(onCreate == null ? Icons.arrow_forward : Icons.add),
                      label: Text(onCreate == null ? 'Open setlists' : 'New service'),
                    ),
                  ]),
                )),
              const SizedBox(height: 25),
              _DashboardSectionTitle('Upcoming services', action: 'View all', onTap: onAllServices),
              const SizedBox(height: 7),
              _DashboardPanel(child: upcoming.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(17),
                    child: Text(services.isEmpty ? 'Nothing scheduled yet.' : 'No other upcoming services.',
                      style: text.bodyMedium?.copyWith(color: colors.onSurfaceVariant)),
                  )
                : Column(children: [
                    for (var i = 0; i < upcoming.length; i++) ...[
                      if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16),
                      _DashboardServiceRow(service: upcoming[i]),
                    ],
                  ])),
              if (needsSetlist > 0 && onReviewSetlist != null) ...[
                const SizedBox(height: 13),
                Material(
                  color: colors.primaryContainer,
                  borderRadius: BorderRadius.circular(13),
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    key: const ValueKey('mobile-home-review-setlist'),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 1),
                    leading: Icon(Icons.playlist_add_rounded, color: colors.onPrimaryContainer),
                    title: Text(needsSetlist == 1 ? 'One service needs a setlist' : '$needsSetlist services need setlists',
                      style: text.bodyMedium?.copyWith(color: colors.onPrimaryContainer, fontWeight: FontWeight.w600)),
                    trailing: Icon(Icons.chevron_right, color: colors.onPrimaryContainer),
                    onTap: onReviewSetlist,
                  ),
                ),
              ],
              const SizedBox(height: 24),
              Padding(
                padding: const EdgeInsets.only(bottom: 9),
                child: Text('Schedule', style: text.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
              ),
              _DashboardPanel(child: Column(children: [
                _ScheduleLink(
                  key: const ValueKey('mobile-home-my-schedule'),
                  icon: Icons.event_available_outlined,
                  label: 'My schedule',
                  subtitle: 'Your assignments and invitations',
                  onTap: onMySchedule,
                ),
                const Divider(height: 1, indent: 16, endIndent: 16),
                _ScheduleLink(
                  key: const ValueKey('mobile-home-calendar'),
                  icon: Icons.calendar_month_outlined,
                  label: 'Service calendar',
                  subtitle: 'All team service dates',
                  onTap: onCalendar,
                ),
              ])),
            ],
          ),
        ),
      ),
    );
  }
}

class _DashboardSectionTitle extends StatelessWidget {
  const _DashboardSectionTitle(this.title, {required this.action, required this.onTap});
  final String title, action;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Row(children: [
    Expanded(child: Text(title, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700))),
    if (onTap != null)
      TextButton(onPressed: onTap,
        style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 5)),
        child: Text(action)),
  ]);
}

class _DashboardPanel extends StatelessWidget {
  const _DashboardPanel({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}

class _NextServiceCard extends StatelessWidget {
  const _NextServiceCard({required this.service, required this.today, this.wide = false});
  final DashboardServiceSummary service;
  final DateTime today;
  final bool wide;

  String get timing {
    final date = service.date;
    if (date == null) return 'Date unavailable';
    final days = DateTime.utc(date.year, date.month, date.day)
      .difference(DateTime.utc(today.year, today.month, today.day)).inDays;
    return days <= 0 ? 'Today' : days == 1 ? 'Tomorrow' : 'In $days days';
  }

  @override
  Widget build(BuildContext context) {
    const amber = Color(0xffe8ad59);
    const ink = Color(0xff202227);
    const muted = Color(0xffd2d3d8);
    final text = Theme.of(context).textTheme;
    final local = MaterialLocalizations.of(context);
    final date = service.date;
    return Container(
      key: ValueKey(wide ? 'desktop-home-next-service' : 'mobile-home-next-service'),
      decoration: BoxDecoration(
        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
          colors: [Color(0xff30333b), ink]),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xff4b4c50)),
      ),
      padding: wide ? const EdgeInsets.all(25) : const EdgeInsets.fromLTRB(18, 15, 18, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const Icon(Icons.event_available_outlined, color: amber, size: 18),
          const SizedBox(width: 8),
          Expanded(child: Text('Next service', style: text.labelLarge?.copyWith(color: amber, fontWeight: FontWeight.w700))),
          Flexible(child: Text(timing, textAlign: TextAlign.end,
            style: text.labelMedium?.copyWith(color: muted))),
        ]),
        const SizedBox(height: 16),
        Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          _ServiceDateTile(date: date, highlighted: true),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(service.name, style: text.headlineSmall?.copyWith(
              color: Colors.white, fontSize: wide ? 29 : 22, fontWeight: FontWeight.w700, height: 1.15)),
            const SizedBox(height: 6),
            Text(date == null ? 'Date unavailable' : local.formatMediumDate(date),
              style: text.bodySmall?.copyWith(color: muted)),
          ])),
        ]),
        const SizedBox(height: 14),
        Row(children: [
          const Icon(Icons.library_music_outlined, color: muted, size: 18),
          const SizedBox(width: 8),
          Expanded(child: Text(service.songCount == 0 ? 'No songs added yet'
            : '${service.songCount} ${service.songCount == 1 ? 'song' : 'songs'} in setlist',
            style: text.bodyMedium?.copyWith(color: muted))),
        ]),
        const SizedBox(height: 17),
        if (wide)
          Wrap(spacing: 10, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            _openButton(text, amber, ink, muted),
            ..._secondaryActions(muted),
          ])
        else ...[
          _openButton(text, amber, ink, muted),
          if (service.onSchedule != null || service.onFlow != null) ...[
            const SizedBox(height: 5),
            Wrap(alignment: WrapAlignment.spaceEvenly, spacing: 5, runSpacing: 0,
              children: _secondaryActions(muted)),
          ],
        ],
      ]),
    );
  }

  Widget _openButton(TextTheme text, Color amber, Color ink, Color muted) => FilledButton.icon(
    key: ValueKey(wide ? 'desktop-home-open-service' : 'mobile-home-open-service'),
    onPressed: service.onOpen,
    style: FilledButton.styleFrom(
      backgroundColor: amber, foregroundColor: ink,
      disabledBackgroundColor: const Color(0xff4c4d54),
      disabledForegroundColor: muted,
      minimumSize: const Size(0, 48),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    iconAlignment: IconAlignment.end,
    icon: const Icon(Icons.arrow_forward_rounded, size: 19),
    label: Text('Open service', style: text.labelLarge?.copyWith(fontWeight: FontWeight.w700)),
  );

  List<Widget> _secondaryActions(Color muted) => [
    if (service.onSchedule != null)
      TextButton.icon(
        key: ValueKey(wide ? 'desktop-home-team-schedule' : 'mobile-home-team-schedule'),
        onPressed: service.onSchedule,
        style: TextButton.styleFrom(foregroundColor: muted,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7)),
        icon: const Icon(Icons.groups_outlined, size: 17), label: const Text('Team schedule')),
    if (service.onFlow != null)
      TextButton.icon(
        key: ValueKey(wide ? 'desktop-home-service-flow' : 'mobile-home-service-flow'),
        onPressed: service.onFlow,
        style: TextButton.styleFrom(foregroundColor: muted,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7)),
        icon: const Icon(Icons.view_agenda_outlined, size: 16), label: const Text('Service flow')),
  ];
}

class _ServiceDateTile extends StatelessWidget {
  const _ServiceDateTile({required this.date, this.highlighted = false});
  final DateTime? date;
  final bool highlighted;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    const months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
    final foreground = highlighted ? const Color(0xffe8ad59) : colors.onPrimaryContainer;
    return Container(
      width: highlighted ? 60 : 48,
      padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 3),
      decoration: BoxDecoration(
        color: highlighted ? const Color(0xff423b34) : colors.primaryContainer,
        borderRadius: BorderRadius.circular(11),
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(date == null ? '—' : months[date!.month - 1].toUpperCase(),
          maxLines: 1, overflow: TextOverflow.ellipsis,
          style: theme.textTheme.labelSmall?.copyWith(color: foreground, fontWeight: FontWeight.w700)),
        Text(date == null ? '—' : '${date!.day}', maxLines: 1, overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleLarge?.copyWith(
            color: foreground, fontSize: highlighted ? 27 : 22, fontWeight: FontWeight.w700)),
      ]),
    );
  }
}

class _DashboardServiceRow extends StatelessWidget {
  const _DashboardServiceRow({required this.service, this.wide = false});
  final DashboardServiceSummary service;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return InkWell(
      onTap: service.onOpen,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: wide ? 19 : 13, vertical: wide ? 17 : 12),
        child: Row(children: [
          _ServiceDateTile(date: service.date),
          const SizedBox(width: 13),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(service.name, style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text([
              if (wide && service.date != null) MaterialLocalizations.of(context).formatMediumDate(service.date!),
              service.songCount == 0 ? 'No songs added' : '${service.songCount} ${service.songCount == 1 ? 'song' : 'songs'}',
            ].join(' · '),
              style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
          ])),
          const SizedBox(width: 5),
          Icon(Icons.chevron_right_rounded, color: colors.onSurfaceVariant, size: 20),
        ]),
      ),
    );
  }
}

class _ScheduleLink extends StatelessWidget {
  const _ScheduleLink({super.key, required this.icon, required this.label, required this.subtitle, required this.onTap});
  final IconData icon;
  final String label, subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 4),
    leading: WorkspaceGlyph(icon),
    title: Text(label, style: Theme.of(context).textTheme.titleMedium),
    subtitle: Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
    trailing: const Icon(Icons.chevron_right_rounded, size: 20),
    onTap: onTap,
  );
}

/// Full-width desktop composition: planning gets the primary column, while
/// the calendar and the member's personal schedule occupy the secondary one.
class DesktopHomeDashboard extends StatelessWidget {
  const DesktopHomeDashboard({
    super.key,
    required this.firstName,
    required this.today,
    required this.services,
    required this.calendar,
    required this.onAllServices,
    required this.onMySchedule,
    required this.onOpenSetlists,
    this.onCreate,
    this.onReviewSetlist,
    this.needsSetlist = 0,
    this.status,
  });

  final String firstName;
  final DateTime today;
  final List<DashboardServiceSummary> services;
  final Widget calendar;
  final VoidCallback? onAllServices, onMySchedule, onOpenSetlists, onCreate, onReviewSetlist;
  final int needsSetlist;
  final Widget? status;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final text = theme.textTheme;
    final local = MaterialLocalizations.of(context);
    final upcoming = services.skip(1).take(6).toList();
    return WorkspacePage(
      maxWidth: 1480,
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        if (status != null) ...[status!, const SizedBox(height: 12)],
        Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 26),
          child: Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(local.formatFullDate(today), style: text.labelLarge?.copyWith(color: colors.onSurfaceVariant)),
              const SizedBox(height: 6),
              Text(firstName.trim().isEmpty ? 'Your workspace' : 'Welcome back, $firstName',
                style: text.headlineMedium?.copyWith(fontSize: 31, letterSpacing: -.9)),
            ])),
            if (onCreate != null) ...[
              const SizedBox(width: 14),
              FilledButton.icon(
                key: const ValueKey('desktop-home-new-service'),
                onPressed: onCreate,
                icon: const Icon(Icons.add, size: 20),
                label: const Text('New service'),
              ),
            ],
          ]),
        ),
        WorkspaceSplit(
          breakpoint: 780, sidebarMaximum: 440,
          primary: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (services.isNotEmpty)
              _NextServiceCard(service: services.first, today: today, wide: true)
            else
              _DashboardPanel(child: Padding(
                padding: const EdgeInsets.all(25),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const WorkspaceGlyph(Icons.event_outlined),
                  const SizedBox(height: 12),
                  Text('No upcoming services', style: text.headlineSmall),
                  const SizedBox(height: 6),
                  Text('Your next planned gathering will appear here.',
                    style: text.bodyMedium?.copyWith(color: colors.onSurfaceVariant)),
                  const SizedBox(height: 14),
                  FilledButton.icon(onPressed: onCreate ?? onOpenSetlists,
                    icon: Icon(onCreate == null ? Icons.arrow_forward : Icons.add),
                    label: Text(onCreate == null ? 'Open setlists' : 'New service')),
                ]),
              )),
            const SizedBox(height: 28),
            _DashboardSectionTitle('Service agenda', action: 'View all services', onTap: onAllServices),
            const SizedBox(height: 9),
            _DashboardPanel(child: upcoming.isEmpty
              ? Padding(padding: const EdgeInsets.all(20), child: Text(
                  services.isEmpty ? 'Nothing scheduled yet.' : 'No other upcoming services.',
                  style: text.bodyMedium?.copyWith(color: colors.onSurfaceVariant)))
              : Column(children: [
                  for (var i = 0; i < upcoming.length; i++) ...[
                    if (i > 0) const Divider(height: 1, indent: 17, endIndent: 17),
                    _DashboardServiceRow(service: upcoming[i], wide: true),
                  ],
                ])),
            if (needsSetlist > 0 && onReviewSetlist != null) ...[
              const SizedBox(height: 16),
              Material(
                color: colors.primaryContainer,
                borderRadius: BorderRadius.circular(14),
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 17, vertical: 6),
                  leading: Icon(Icons.playlist_add_rounded, color: colors.onPrimaryContainer),
                  title: Text(needsSetlist == 1 ? 'One service needs a setlist' : '$needsSetlist services need setlists',
                    style: text.titleMedium?.copyWith(color: colors.onPrimaryContainer)),
                  subtitle: Text('Review the next unplanned service', style: text.bodySmall?.copyWith(color: colors.onPrimaryContainer)),
                  trailing: Icon(Icons.chevron_right, color: colors.onPrimaryContainer),
                  onTap: onReviewSetlist,
                ),
              ),
            ],
          ]),
          secondary: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            calendar,
            const SizedBox(height: 22),
            Text('My schedule', style: text.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            _DashboardPanel(child: _ScheduleLink(
              key: const ValueKey('desktop-home-my-schedule'),
              icon: Icons.event_available_outlined,
              label: 'Assignments & invitations',
              subtitle: 'View and respond to your schedule',
              onTap: onMySchedule,
            )),
          ]),
        ),
      ],
    );
  }
}
