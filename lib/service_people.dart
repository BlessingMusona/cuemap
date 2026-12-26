import 'package:flutter/material.dart';

import 'cue_dialogs.dart';
import 'cuemap_design.dart';
import 'schedule_data.dart';

class ServiceRoleChoice {
  const ServiceRoleChoice(this.userId, this.roles, this.confirmNow);
  final String userId;
  final List<String> roles;
  final bool confirmNow;
}

/// Choose one approved member and any number of new roles for this service.
/// Existing assignments remain visible but cannot be selected again.
class ServiceRolePicker extends StatefulWidget {
  const ServiceRolePicker({
    super.key, required this.data, required this.service,
    this.initialUserId,
  });
  final ScheduleData data;
  final ScheduleService service;
  final String? initialUserId;

  @override
  State<ServiceRolePicker> createState() => _ServiceRolePickerState();
}

class _ServiceRolePickerState extends State<ServiceRolePicker> {
  String search = '';
  ScheduleMember? picked;
  final selectedRoles = <String>{};
  bool confirmNow = false;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialUserId;
    final member = initial == null ? null : widget.data.member(initial);
    if (member?.approved == true) picked = member;
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final selected = picked;
    final members = data.members.where((member) => member.approved &&
      '${member.name} ${member.username} ${member.instruments.join(' ')}'
          .toLowerCase().contains(search.trim().toLowerCase())).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final roles = selected == null ? <String>[] : serviceRolesFor(selected);
    final warnings = selected == null ? <String>[]
        : data.assignmentWarnings(widget.service, selected.id);
    final colors = Theme.of(context).colorScheme;

    return CueDialog(
      title: const Text('Add people to service'),
      subtitle: widget.service.name,
      icon: Icons.person_add_alt_1_outlined,
      scrollable: true,
      content: SizedBox(width: 520, child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            onChanged: (value) => setState(() => search = value),
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search), hintText: 'Find team member',
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 160,
            child: members.isEmpty
              ? const Center(child: Text('No approved matching members.'))
              : ListView.builder(
                  itemCount: members.length,
                  itemBuilder: (context, index) {
                    final member = members[index];
                    return ListTile(
                      key: ValueKey('service-member-${member.id}'),
                      dense: true,
                      selected: selected?.id == member.id,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                      leading: Icon(selected?.id == member.id
                        ? Icons.radio_button_checked : Icons.radio_button_unchecked),
                      title: Text(member.name),
                      subtitle: member.instruments.isEmpty ? null
                        : Text(member.instruments.join(' · ')),
                      onTap: () => setState(() {
                        if (picked?.id == member.id) return;
                        picked = member;
                        selectedRoles.clear();
                      }),
                    );
                  },
                ),
          ),
          if (selected != null) ...[
            const Divider(height: 24),
            Text(selected.name, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 5),
            const Text('Select one or more service roles'),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 6, children: [
              for (final role in roles)
                FilterChip(
                  key: ValueKey('service-role-$role'),
                  label: Text(data.alreadyAssigned(widget.service.id, selected.id, role)
                    ? '$role · assigned' : role),
                  selected: selectedRoles.contains(role),
                  onSelected: !data.canManage ||
                      data.alreadyAssigned(widget.service.id, selected.id, role)
                    ? null : (checked) => setState(() {
                        if (checked) {
                          selectedRoles.add(role);
                        } else {
                          selectedRoles.remove(role);
                        }
                      }),
                ),
            ]),
            if (warnings.isNotEmpty) ...[
              const SizedBox(height: 14),
              Text('Possible scheduling conflict', style: TextStyle(
                fontWeight: FontWeight.w600, color: colors.onSurface)),
              for (final warning in warnings)
                Text(warning, style: TextStyle(color: colors.onSurfaceVariant)),
              const Text('Service times are not recorded; you may still assign this musician.'),
            ],
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: confirmNow,
              onChanged: (value) => setState(() => confirmNow = value),
              title: const Text('Confirm roles now'),
              subtitle: const Text('Skip waiting for a reply. Each role can still be accepted or declined.'),
            ),
          ],
        ],
      )),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          key: const ValueKey('submit-service-roles'),
          onPressed: !data.canManage || selected == null || selectedRoles.isEmpty
            ? null : () => Navigator.pop(context, ServiceRoleChoice(
                selected.id, List.unmodifiable(selectedRoles), confirmNow,
              )),
          child: Text(selectedRoles.isEmpty ? 'Add roles'
            : confirmNow ? 'Confirm ${selectedRoles.length} ${selectedRoles.length == 1 ? 'role' : 'roles'}'
            : 'Invite for ${selectedRoles.length} ${selectedRoles.length == 1 ? 'role' : 'roles'}'),
        ),
      ],
    );
  }
}

/// Render one roster row per person, with a distinct status and actions for
/// each role. Editors and viewers cannot use admin actions.
class ServicePeopleRoster extends StatelessWidget {
  const ServicePeopleRoster({
    super.key, required this.data, required this.service,
    required this.today, required this.onAdd, required this.onRespond,
    required this.onConfirm, required this.onRemove,
  });
  final ScheduleData data;
  final ScheduleService service;
  final DateTime today;
  final ValueChanged<String?> onAdd;
  final void Function(ScheduleAssignment, String) onRespond;
  final ValueChanged<ScheduleAssignment> onConfirm, onRemove;

  @override
  Widget build(BuildContext context) {
    final people = servicePeople(data, service.id);
    final date = service.date;
    final past = date != null &&
        date.isBefore(DateTime(today.year, today.month, today.day));
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      WorkspaceHeading('Assigned people',
        action: data.canManage ? FilledButton.icon(
          key: const ValueKey('service-add-people'),
          onPressed: () => onAdd(null),
          icon: const Icon(Icons.person_add_alt, size: 18),
          label: const Text('Add people'),
        ) : null,
      ),
      const SizedBox(height: 12),
      if (people.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 12),
          child: Text('No people assigned to this service.'),
        )
      else
        WorkspacePanel(padding: EdgeInsets.zero, child: Column(children: [
          for (var index = 0; index < people.length; index++) ...[
            if (index > 0) const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  CircleAvatar(
                    radius: 18, backgroundColor: colors.primaryContainer,
                    foregroundColor: colors.onPrimaryContainer,
                    child: Text(data.memberName(people[index].userId).trim().isEmpty
                      ? '?' : String.fromCharCode(data.memberName(people[index].userId).trim().runes.first).toUpperCase()),
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: Text(data.memberName(people[index].userId),
                    key: ValueKey('roster-person-${people[index].userId}'),
                    style: theme.textTheme.titleMedium)),
                  if (data.canManage && data.member(people[index].userId)?.approved == true)
                    TextButton(
                      key: ValueKey('roster-add-${people[index].userId}'),
                      onPressed: () => onAdd(people[index].userId),
                      child: const Text('Add roles'),
                    ),
                ]),
                const SizedBox(height: 9),
                for (final assignment in people[index].assignments)
                  _PersonRoleRow(
                    key: ValueKey('roster-role-${assignment.id}'),
                    assignment: assignment,
                    onRespond: assignment.userId == data.userId && !past
                      ? (value) => onRespond(assignment, value) : null,
                    onConfirm: data.canManage && assignment.canConfirm
                      ? () => onConfirm(assignment) : null,
                    onRemove: data.canManage ? () => onRemove(assignment) : null,
                  ),
                if (data.canManage)
                  for (final warning in data.assignmentWarnings(service, people[index].userId))
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(warning, style: theme.textTheme.bodySmall?.copyWith(color: colors.tertiary)),
                    ),
              ]),
            ),
          ],
        ])),
    ]);
  }
}

class _PersonRoleRow extends StatelessWidget {
  const _PersonRoleRow({
    super.key, required this.assignment,
    this.onRespond, this.onConfirm, this.onRemove,
  });
  final ScheduleAssignment assignment;
  final ValueChanged<String>? onRespond;
  final VoidCallback? onConfirm, onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final positive = assignment.status == 'accepted' || assignment.isConfirmed;
    final color = positive
      ? (theme.brightness == Brightness.dark ? const Color(0xffa3dcb8) : const Color(0xff276c45))
      : assignment.status == 'declined' ? colors.error : colors.primary;
    final actions = <Widget>[
      if (onRespond != null) ...[
        TextButton(
          key: ValueKey('role-accept-${assignment.id}'),
          onPressed: assignment.status == 'accepted' ? null : () => onRespond!('accepted'),
          child: const Text('Accept'),
        ),
        TextButton(
          key: ValueKey('role-decline-${assignment.id}'),
          onPressed: assignment.status == 'declined' ? null : () => onRespond!('declined'),
          child: const Text('Decline'),
        ),
      ],
      if (onConfirm != null)
        TextButton(
          key: ValueKey('role-confirm-${assignment.id}'),
          onPressed: onConfirm, child: const Text('Confirm'),
        ),
      if (onRemove != null)
        IconButton(
          key: ValueKey('role-remove-${assignment.id}'),
          tooltip: 'Remove ${assignment.role}',
          onPressed: onRemove, icon: const Icon(Icons.person_remove_outlined, size: 19),
        ),
    ];
    final status = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .09), borderRadius: BorderRadius.circular(6)),
      child: Text(scheduleStatus(assignment.status),
        style: theme.textTheme.labelMedium?.copyWith(color: color, fontWeight: FontWeight.w600)),
    );
    final details = Wrap(spacing: 10, runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center, children: [
        Text(assignment.role, style: theme.textTheme.bodyMedium),
        status,
      ]);
    return Padding(
      padding: const EdgeInsets.only(top: 5, bottom: 5),
      child: LayoutBuilder(builder: (context, box) {
        if (box.maxWidth >= 660) {
          return Row(children: [
            Expanded(child: details),
            if (actions.isNotEmpty) Wrap(spacing: 4, children: actions),
          ]);
        }
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          details,
          if (actions.isNotEmpty) Wrap(spacing: 4, children: actions),
        ]);
      }),
    );
  }
}
