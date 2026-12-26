import 'service_plan.dart' show calendarDay, parseServiceDate, serviceDateKey;

const scheduleRoles = [
  'Worship leader', 'Music director', 'Piano', 'Keys', 'Violin',
  'Acoustic guitar', 'Electric guitar', 'Bass', 'Drums', 'Vocals', 'Production',
];

String scheduleStatus(String value) => switch (value) {
  'accepted' => 'Accepted',
  'confirmed' => 'Confirmed by admin',
  'declined' => 'Declined',
  'available' => 'Available',
  'tentative' => 'Tentative',
  'unavailable' => 'Unavailable',
  _ => 'Pending',
};

class ScheduleMember {
  ScheduleMember(Map row)
      : id = '${row['user_id']}',
        permission = '${row['permission']}',
        instruments = List<String>.unmodifiable(((row['instruments'] as List?) ?? []).map((v) => '$v')),
        profile = Map<String, dynamic>.unmodifiable(
          row['profiles'] is Map ? Map<String, dynamic>.from(row['profiles'] as Map) : {},
        );
  final String id;
  final String permission;
  final List<String> instruments;
  final Map<String, dynamic> profile;
  String get name => (profile['display_name'] ?? profile['username'] ?? 'Team member').toString();
  String get username => (profile['username'] ?? '').toString();
  bool get approved => profile['status'] == 'approved';
  bool get owner => profile['is_owner'] == true;
}

class ScheduleService {
  ScheduleService(Map row)
      : id = '${row['id']}', name = (row['name'] ?? 'Service').toString(),
        date = parseServiceDate(row['service_date']);
  final String id;
  final String name;
  final DateTime? date;
}

class ScheduleAssignment {
  ScheduleAssignment(Map row)
      : id = '${row['id']}', serviceId = '${row['service_id']}',
        userId = '${row['user_id']}', role = '${row['role']}',
        status = '${row['status']}',
        confirmedBy = row['confirmed_by']?.toString(),
        confirmedAt = DateTime.tryParse(row['confirmed_at']?.toString() ?? '');
  final String id, serviceId, userId, role, status;
  final String? confirmedBy;
  final DateTime? confirmedAt;
  bool get canConfirm => status == 'pending';
  bool get isConfirmed => status == 'confirmed';
}

class ScheduleAvailability {
  ScheduleAvailability(Map row)
      : userId = '${row['user_id']}',
        date = parseServiceDate(row['availability_date']),
        status = '${row['status']}';
  final String userId, status;
  final DateTime? date;
}

class ScheduleRehearsal {
  ScheduleRehearsal(Map row)
      : id = '${row['id']}', serviceId = '${row['service_id']}',
        name = '${row['name']}', date = parseServiceDate(row['rehearsal_date']),
        time = '${row['rehearsal_time']}', location = (row['location'] ?? '').toString(),
        revision = row['revision'];
  final String id, serviceId, name, time, location;
  final DateTime? date;
  final Object? revision;
}

class RehearsalDraft {
  const RehearsalDraft({required this.name, required this.date, required this.time, required this.location});
  final String name, time, location;
  final DateTime date;
  Map<String, dynamic> toValues() => {
    'name': name.trim(), 'rehearsal_date': serviceDateKey(date),
    'rehearsal_time': time, 'location': location.trim(),
  };
}

class ScheduleData {
  ScheduleData({
    required this.teamId, required this.teamName, required this.creatorId,
    required this.userId, required this.isOwner,
    required this.members, required this.services, required this.assignments,
    required this.availability, required this.rehearsals,
    this.requirements=const [], this.templates=const [], this.notifications=const [],
  });
  final String teamId, teamName, creatorId, userId;
  final bool isOwner;
  final List<ScheduleMember> members;
  final List<ScheduleService> services;
  final List<ScheduleAssignment> assignments;
  final List<ScheduleAvailability> availability;
  final List<ScheduleRehearsal> rehearsals;
  final List<RoleRequirement> requirements;
  final List<ScheduleTemplate> templates;
  final List<ScheduleNotification> notifications;

  ScheduleMember? member(String id) {
    for (final m in members) { if (m.id == id) return m; }
    return null;
  }
  ScheduleService? service(String id) {
    for (final s in services) { if (s.id == id) return s; }
    return null;
  }

  bool get isMember => member(userId)?.approved == true;
  bool get canManage => isOwner || (isMember && member(userId)?.permission == 'admin');
  String memberName(String id) => member(id)?.name ?? 'Team member';
  String permissionLabel(ScheduleMember m) => m.owner ? 'Owner' : m.id == creatorId ? 'ADMIN' : m.permission;

  List<ScheduleAssignment> forService(String id) =>
      assignments.where((a) => a.serviceId == id).toList()
        ..sort((a,b) {
          final order = a.role.compareTo(b.role);
          return order == 0 ? memberName(a.userId).compareTo(memberName(b.userId)) : order;
        });

  List<ScheduleAssignment> forMember(String id, {required bool past, required DateTime now}) {
    final day = calendarDay(now);
    final rows = assignments.where((a) {
      final date = service(a.serviceId)?.date;
      return a.userId == id && date != null && date.isBefore(day) == past;
    }).toList();
    rows.sort((a,b) {
      final x = service(a.serviceId)!.date!, y = service(b.serviceId)!.date!;
      return past ? y.compareTo(x) : x.compareTo(y);
    });
    return rows;
  }

  String? availabilityOn(String id, DateTime date) {
    final day = calendarDay(date);
    for (final item in availability) {
      if (item.userId == id && item.date == day) return item.status;
    }
    return null;
  }

  bool alreadyAssigned(String serviceId, String userId, String role) =>
      assignments.any((a) => a.serviceId == serviceId && a.userId == userId && a.role == role);

  /// Advisory only: a service is date-only, so overlaps cannot be confirmed.
  /// Checks are limited to rows visible to the current team/session.
  List<String> assignmentWarnings(ScheduleService target, String userId) {
    final date = target.date;
    if (date == null) return [];
    final output = <String>[];
    final available = availabilityOn(userId,date);
    if (available == 'unavailable') output.add('Marked unavailable on this date.');
    if (available == 'tentative') output.add('Availability is tentative on this date.');
    final otherIds = assignments
        .where((a) => a.userId == userId && a.serviceId != target.id &&
            a.status != 'declined' && service(a.serviceId)?.date == date)
        .map((a) => a.serviceId).toSet();
    for (final id in otherIds) {
      output.add('Also assigned to ${service(id)?.name ?? 'another service'} on this date.');
    }
    return output;
  }

  List<RoleCoverage> coverage(String serviceId) {
    final roster=forService(serviceId).where((a)=>member(a.userId)?.approved==true).toList();
    final rows=requirements.where((r)=>r.serviceId==serviceId).toList()
      ..sort((a,b)=>a.role.compareTo(b.role));
    return rows.map((r)=>RoleCoverage(r,
      roster.where((a)=>a.role==r.role&&(a.status=='accepted'||a.isConfirmed)).map((a)=>a.userId).toSet().length,
      roster.where((a)=>a.role==r.role&&a.status=='pending').map((a)=>a.userId).toSet().length,
    )).toList();
  }

  List<ScheduleAssignment> reminders(DateTime now) {
    final start=calendarDay(now);
    final end=DateTime(start.year,start.month,start.day+3);
    return forMember(userId,past:false,now:start).where((a){
      final date=service(a.serviceId)?.date;
      return date!=null&&!date.isAfter(end)&&a.status!='declined';
    }).toList();
  }

  List<ScheduleRehearsal> rehearsalReminders(DateTime now) {
    final start=calendarDay(now);
    final end=DateTime(start.year,start.month,start.day+3);
    final myServices=assignments.where((a)=>a.userId==userId&&a.status!='declined').map((a)=>a.serviceId).toSet();
    final items=rehearsals.where((r)=>myServices.contains(r.serviceId)&&r.date!=null&&!r.date!.isBefore(start)&&!r.date!.isAfter(end)).toList();
    items.sort((a,b){final byDate=a.date!.compareTo(b.date!);return byDate==0?a.time.compareTo(b.time):byDate;});
    return items;
  }

  int get unread => notifications.where((n)=>!n.isRead).length;

  List<ScheduleRehearsal> rehearsalsFor(String serviceId) =>
      rehearsals.where((r) => r.serviceId == serviceId).toList()
        ..sort((a,b) {
          final date = (a.date ?? DateTime(9999)).compareTo(b.date ?? DateTime(9999));
          return date == 0 ? a.time.compareTo(b.time) : date;
        });
}

class RoleRequirement {
  RoleRequirement(Map row):serviceId='${row['service_id']}',role='${row['role']}',
    needed=(row['needed'] as num).toInt();
  final String serviceId,role;
  final int needed;
}

class RoleCoverage {
  const RoleCoverage(this.requirement,this.confirmed,this.pending);
  final RoleRequirement requirement;
  // Confirmed here includes personal acceptance and admin confirmation.
  final int confirmed,pending;
  int get filled => confirmed.clamp(0,requirement.needed).toInt();
  int get missing => requirement.needed-filled;
}

class ScheduleTemplate {
  ScheduleTemplate(Map row):id='${row['id']}',name='${row['name']}',
    serviceName='${row['service_name']}',
    songCount=(row['song_ids'] as List?)?.length??0,
    roleCount=(row['roles'] is Map?(row['roles'] as Map).length:0);
  final String id,name,serviceName;
  final int songCount,roleCount;
}

class ScheduleNotification {
  ScheduleNotification(Map row):id='${row['id']}',serviceId='${row['service_id']}',
    kind='${row['kind']}',title='${row['title']}',detail='${row['detail']}',
    createdAt=DateTime.tryParse('${row['created_at']}')?.toLocal(),
    isRead=row['read_at']!=null;
  final String id,serviceId,kind,title,detail;
  final DateTime? createdAt;
  final bool isRead;
}

String readinessLabel(List<RoleCoverage> coverage) {
  if(coverage.isEmpty)return 'No role requirements set';
  final required=coverage.fold<int>(0,(sum,r)=>sum+r.requirement.needed);
  final filled=coverage.fold<int>(0,(sum,r)=>sum+r.filled);
  return filled==required?'All $required ${required==1?'position':'positions'} filled':'$filled of $required positions filled';
}


/// A roster groups a person's independent role assignments without merging
/// their responses or losing the assignment IDs used by existing RPCs.
class ServicePersonRoles {
  const ServicePersonRoles(this.userId, this.assignments);
  final String userId;
  final List<ScheduleAssignment> assignments;
}

List<ServicePersonRoles> servicePeople(ScheduleData data, String serviceId) {
  final byMember = <String, List<ScheduleAssignment>>{};
  for (final assignment in data.forService(serviceId)) {
    byMember.putIfAbsent(assignment.userId, () => []).add(assignment);
  }
  return [
    for (final entry in byMember.entries)
      ServicePersonRoles(entry.key, List.unmodifiable(entry.value)),
  ]..sort((a, b) {
    final name = data.memberName(a.userId).toLowerCase()
        .compareTo(data.memberName(b.userId).toLowerCase());
    return name == 0 ? a.userId.compareTo(b.userId) : name;
  });
}

List<String> serviceRolesFor(ScheduleMember member) => {
  ...scheduleRoles,
  ...member.instruments.map((role) => role.trim())
      .where((role) => role.isNotEmpty && role.length <= 80),
}.toList();

/// Since the deployed database already supports one role per assignment,
/// report every successful and failed operation instead of implying that a
/// series of independent RPCs is an atomic transaction.
class ServiceRoleBatchResult {
  const ServiceRoleBatchResult(this.added, this.failed);
  final List<String> added;
  final Map<String, String> failed;
  bool get complete => failed.isEmpty;
}

Future<ServiceRoleBatchResult> submitServiceRoles(
  Iterable<String> roles,
  Future<void> Function(String role) submit,
) async {
  final normalized = roles.map((role) => role.trim()).toSet().toList();
  if (normalized.isEmpty || normalized.any((role) => role.isEmpty || role.length > 80)) {
    throw ArgumentError('Choose at least one valid service role.');
  }
  final added = <String>[];
  final failed = <String, String>{};
  for (final role in normalized) {
    try {
      await submit(role);
      added.add(role);
    } catch (error) {
      failed[role] = error.toString();
    }
  }
  return ServiceRoleBatchResult(List.unmodifiable(added), Map.unmodifiable(failed));
}
