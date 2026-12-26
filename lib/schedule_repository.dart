import 'package:supabase_flutter/supabase_flutter.dart';
import 'schedule_data.dart';
import 'service_plan.dart' show serviceDateKey;

class ScheduleRepository {
  ScheduleRepository(this.db);
  final SupabaseClient db;

  Future<List<Map<String, dynamic>>> _all(
    Future<List<Map<String, dynamic>>> Function(int, int) fetch,
  ) async {
    const size = 500;
    final output = <Map<String, dynamic>>[];
    for (var start = 0;;) {
      final page = await fetch(start, start + size - 1);
      output.addAll(page);
      if (page.length < size) return output;
      start += page.length;
    }
  }

  /// Lightweight home feed. Do not download every member's assignments or
  /// load availability, templates and notifications just to show this tab.
  Future<List<ScheduleAssignment>> loadMyAssignments(String teamId) async {
    final uid = db.auth.currentUser?.id;
    if (uid == null) throw StateError('Sign in again to view assignments.');
    final rows = await _all((start, end) async =>
      await db.from('cuemap_service_assignments')
        .select('id,service_id,user_id,role,status')
        .eq('team_id', teamId).eq('user_id', uid)
        .order('id').range(start, end));
    if (db.auth.currentUser?.id != uid) throw StateError('Your session changed.');
    return rows.map(ScheduleAssignment.new).toList();
  }

  Future<ScheduleData> load(String teamId) async {
    final uid = db.auth.currentUser?.id;
    if (uid == null) throw StateError('Sign in again to access scheduling.');
    final profile = await db.from('profiles').select('id,is_owner,status').eq('id', uid).single();
    if (profile['status'] != 'approved') throw StateError('Account approval required.');
    final team = await db.from('teams').select('id,name,creator').eq('id', teamId).single();
    final rows = await Future.wait<List<Map<String,dynamic>>>([
      _all((start,end) async => await db.from('members')
          .select('user_id,permission,instruments,profiles(username,display_name,is_owner,status)')
          .eq('team_id',teamId).order('user_id').range(start,end)),
      _all((start,end) async => await db.from('setlists')
          .select('id,name,service_date').eq('team_id',teamId)
          .order('service_date').order('id').range(start,end)),
      _all((start,end) async => await db.from('cuemap_service_assignments')
          .select().eq('team_id',teamId).order('id').range(start,end)),
      _all((start,end) async => await db.from('cuemap_team_availability')
          .select().eq('team_id',teamId).order('availability_date').order('user_id').range(start,end)),
      _all((start,end) async => await db.from('cuemap_service_rehearsals')
          .select().eq('team_id',teamId).order('rehearsal_date').order('id').range(start,end)),
      _all((start,end) async => await db.from('cuemap_role_requirements')
          .select('service_id,role,needed').eq('team_id',teamId).order('service_id').order('role').range(start,end)),
      _all((start,end) async => await db.from('cuemap_service_templates')
          .select('id,name,service_name,song_ids,roles').eq('team_id',teamId).order('name').order('id').range(start,end)),
      db.from('cuemap_schedule_notifications').select('id,service_id,kind,title,detail,created_at,read_at')
          .eq('team_id',teamId).eq('user_id',uid).order('created_at',ascending:false).limit(100),
    ]);
    final members=rows[0], services=rows[1], assignments=rows[2],
      availability=rows[3], rehearsals=rows[4];
    if (db.auth.currentUser?.id != uid) throw StateError('Your session changed.');
    return ScheduleData(
      teamId: teamId, teamName: '${team['name']}', creatorId: '${team['creator']}',
      userId: uid, isOwner: profile['is_owner'] == true,
      members: members.map(ScheduleMember.new).toList(),
      services: services.map(ScheduleService.new).toList(),
      assignments: assignments.map(ScheduleAssignment.new).toList(),
      availability: availability.map(ScheduleAvailability.new).toList(),
      rehearsals: rehearsals.map(ScheduleRehearsal.new).toList(),
      requirements: rows[5].map(RoleRequirement.new).toList(),
      templates: rows[6].map(ScheduleTemplate.new).toList(),
      notifications: rows[7].map(ScheduleNotification.new).toList(),
    );
  }

  Future<void> setRequiredRole(String serviceId,String role,int needed) async {
    await db.rpc('cuemap_set_required_role',params:{'p_service':serviceId,'p_role':role,'p_needed':needed});
  }

  Future<void> saveTemplate(String serviceId,String name) async {
    await db.rpc('cuemap_save_service_template',params:{'p_service':serviceId,'p_name':name});
  }

  Future<void> removeTemplate(String id) async {
    await db.rpc('cuemap_remove_service_template',params:{'p_template':id});
  }

  Future<void> useTemplate(String id,String name,DateTime date) async {
    await db.rpc('cuemap_use_service_template',params:{'p_template':id,'p_name':name,'p_day':serviceDateKey(date)});
  }

  Future<void> repeatService(String id,DateTime date,int count,bool copyPeople,bool confirmNow) async {
    await db.rpc('cuemap_repeat_service',params:{'p_service':id,'p_first':serviceDateKey(date),'p_count':count,
      'p_copy_people':copyPeople,'p_confirm':confirmNow});
  }

  Future<void> markNotificationsRead(String teamId) async {
    await db.rpc('cuemap_mark_schedule_notifications_read',params:{'p_team':teamId});
  }

  Future<void> invite(String serviceId, String userId, String role, {bool confirmNow = false}) async {
    if (confirmNow) {
      await db.rpc('cuemap_assign_service_member_with_confirmation',
        params: {'p_service':serviceId,'p_user':userId,'p_role':role,'p_confirm':true});
    } else {
      await db.rpc('cuemap_assign_service_member',
        params: {'p_service':serviceId,'p_user':userId,'p_role':role});
    }
  }

  Future<ServiceRoleBatchResult> inviteRoles(
    String serviceId, String userId, Iterable<String> roles, {bool confirmNow = false}
  ) async {
    final actor = db.auth.currentUser?.id;
    if (actor == null) throw StateError('Sign in again to manage service people.');
    return submitServiceRoles(roles, (role) async {
      if (db.auth.currentUser?.id != actor) throw StateError('Your session changed.');
      // Existing RPCs derive the service team, require an admin/owner, check
      // membership, and reject a duplicate service/person/role combination.
      await invite(serviceId, userId, role, confirmNow: confirmNow);
    });
  }

  Future<void> confirmAssignment(String assignmentId) async {
    await db.rpc('cuemap_confirm_assignment',params: {'p_assignment':assignmentId});
  }

  Future<void> respond(String assignmentId, String response) async {
    await db.rpc('cuemap_respond_assignment',
      params: {'p_assignment':assignmentId,'p_response':response});
  }

  Future<void> removeAssignment(String teamId, String assignmentId) async {
    final result = await db.from('cuemap_service_assignments').delete()
        .eq('team_id',teamId).eq('id',assignmentId).select('id');
    if (result.isEmpty) throw StateError('Invitation unavailable or access changed.');
  }

  Future<void> availability(String teamId, DateTime date, String? status) async {
    await db.rpc('cuemap_set_availability',
      params: {'p_team':teamId,'p_date':serviceDateKey(date),'p_status':status});
  }

  Future<void> saveRehearsal(String teamId, String serviceId, RehearsalDraft draft, {ScheduleRehearsal? existing}) async {
    if (existing == null) {
      await db.from('cuemap_service_rehearsals').insert({
        ...draft.toValues(),'team_id':teamId,'service_id':serviceId,
      }).select('id').single();
    } else {
      final revision = existing.revision;
      if (revision == null) throw StateError('Reopen the latest rehearsal.');
      final changed = await db.from('cuemap_service_rehearsals')
          .update(draft.toValues())
          .eq('id',existing.id).eq('team_id',teamId).eq('service_id',serviceId)
          .eq('revision',revision).select('id');
      if (changed.isEmpty) throw StateError('Rehearsal changed or access was removed. Refresh before editing.');
    }
  }

  Future<void> removeRehearsal(String teamId, ScheduleRehearsal rehearsal) async {
    final revision = rehearsal.revision;
    if (revision == null) throw StateError('Reopen the latest rehearsal.');
    final changed = await db.from('cuemap_service_rehearsals').delete()
        .eq('id',rehearsal.id).eq('team_id',teamId).eq('revision',revision).select('id');
    if (changed.isEmpty) throw StateError('Rehearsal changed or access was removed.');
  }
}
