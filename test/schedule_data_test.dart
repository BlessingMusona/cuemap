import 'package:flutter_test/flutter_test.dart';
import 'package:cuemap/schedule_data.dart';

ScheduleMember member(String id,String permission,{bool approved=true})=>ScheduleMember({
  'user_id':id,'permission':permission,'instruments':['Piano'],
  'profiles':{'display_name':id,'status':approved?'approved':'pending'},
});
ScheduleService service(String id,String date)=>ScheduleService({'id':id,'name':id,'service_date':date});
ScheduleAssignment assignment(String id,String service,String user,String status,{String role='Piano'})=>ScheduleAssignment({
  'id':id,'service_id':service,'user_id':user,'role':role,'status':status,
});

ScheduleData fixture({String user='admin',bool owner=false})=>ScheduleData(
  teamId:'team',teamName:'Worship',creatorId:'admin',userId:user,isOwner:owner,
  members:[member('admin','admin'),member('editor','editor'),member('viewer','viewer'),member('pending','admin',approved:false)],
  services:[
    service('past','2026-12-13'),service('target','2026-12-20'),
    service('same','2026-12-20'),service('declined','2026-12-20'),
    service('later','2026-12-27'),
  ],
  assignments:[
    assignment('1','past','viewer','accepted'),
    assignment('2','target','viewer','pending'),
    assignment('3','same','viewer','confirmed'),
    assignment('4','declined','viewer','declined'),
    assignment('5','later','viewer','pending'),
    assignment('6','same','viewer','pending',role:'Vocals'),
    assignment('7','target','editor','accepted'),
    assignment('8','target','pending','accepted',role:'Drums'),
  ],
  requirements:[
    RoleRequirement({'service_id':'target','role':'Piano','needed':2}),
    RoleRequirement({'service_id':'target','role':'Drums','needed':1}),
    RoleRequirement({'service_id':'same','role':'Piano','needed':1}),
  ],
  templates:[
    ScheduleTemplate({'id':'t','name':'Sunday','service_name':'Sunday worship','song_ids':['a','a','b'],'roles':{'Piano':1,'Drums':1}}),
  ],
  notifications:[
    ScheduleNotification({'id':'n1','service_id':'target','kind':'assignment','title':'New invitation','detail':'Piano','created_at':'2026-12-18T12:00:00Z','read_at':null}),
    ScheduleNotification({'id':'n2','service_id':'same','kind':'confirmed','title':'Assignment confirmed by admin','detail':'Piano','created_at':'2026-12-18T10:00:00Z','read_at':'2026-12-18T11:00:00Z'}),
  ],
  availability:[
    ScheduleAvailability({'user_id':'viewer','availability_date':'2026-12-20','status':'unavailable'}),
    ScheduleAvailability({'user_id':'editor','availability_date':'2026-12-20','status':'tentative'}),
  ],
  rehearsals:[
    ScheduleRehearsal({'id':'r1','service_id':'target','name':'Practice','rehearsal_date':'2026-12-19','rehearsal_time':'18:00:00','revision':1}),
    ScheduleRehearsal({'id':'r2','service_id':'target','name':'Soundcheck','rehearsal_date':'2026-12-19','rehearsal_time':'09:00:00','revision':1}),
  ],
);

void main(){
  test('only approved team admins and owner manage scheduling',(){
    expect(fixture().canManage,isTrue);
    expect(fixture(user:'editor').canManage,isFalse);
    expect(fixture(user:'viewer').canManage,isFalse);
    expect(fixture(user:'pending').canManage,isFalse);
    expect(fixture(user:'owner',owner:true).canManage,isTrue);
    expect(fixture(user:'owner',owner:true).isMember,isFalse);
  });

  test('same-day warnings are advisory and deduplicated by service',(){
    final d=fixture();
    final warnings=d.assignmentWarnings(d.service('target')!,'viewer');
    expect(warnings,hasLength(2));
    expect(warnings.first,contains('unavailable'));
    expect(warnings.last,contains('same'));
    expect(warnings.join(' '),isNot(contains('declined')));
    expect(warnings.join(' '),isNot(contains('later')));
    expect(d.assignmentWarnings(d.service('target')!,'editor').single,contains('tentative'));
  });

  test('admin confirmation is not personal acceptance and is no longer pending',(){
    final d=fixture();
    final a=d.forService('same').firstWhere((a)=>a.id=='3');
    expect(a.isConfirmed,isTrue);
    expect(a.canConfirm,isFalse);
    expect(scheduleStatus(a.status),'Confirmed by admin');
    expect(a.status,isNot('accepted'));
    final pending=d.forService('target').firstWhere((a)=>a.id=='2');
    expect(pending.canConfirm,isTrue);
    expect(d.forService('target').firstWhere((a)=>a.id=='7').canConfirm,isFalse);
    expect(d.forService('declined').single.canConfirm,isFalse);
    final audited=ScheduleAssignment({
      'id':'audit','service_id':'target','user_id':'viewer','role':'Piano',
      'status':'confirmed','confirmed_by':'admin','confirmed_at':'2026-12-18T15:00:00Z',
    });
    expect(audited.confirmedBy,'admin');
    expect(audited.confirmedAt,DateTime.utc(2026,12,18,15));
  });

  test('past and upcoming invitations include today correctly',(){
    final d=fixture(user:'viewer');
    expect(d.forMember('viewer',past:true,now:DateTime(2026,12,20)).single.serviceId,'past');
    expect(d.forMember('viewer',past:false,now:DateTime(2026,12,20,22)),hasLength(5));
    expect(d.forMember('viewer',past:false,now:DateTime(2026,12,20)).last.serviceId,'later');
  });

  test('multiple roles are separate invitations; identical roles duplicate',(){
    final d=fixture();
    expect(d.alreadyAssigned('same','viewer','Piano'),isTrue);
    expect(d.alreadyAssigned('same','viewer','Vocals'),isTrue);
    expect(d.alreadyAssigned('same','viewer','Drums'),isFalse);
    expect(d.forService('same'),hasLength(2));
    expect(d.permissionLabel(d.member('admin')!),'ADMIN');
  });

  test('readiness counts approved accepted and admin-confirmed roles but not pending or unapproved',(){
    final d=fixture();
    final target=d.coverage('target');
    final piano=target.firstWhere((r)=>r.requirement.role=='Piano');
    expect(piano.filled,1);
    expect(piano.pending,1);
    expect(piano.missing,1);
    expect(target.firstWhere((r)=>r.requirement.role=='Drums').filled,0);
    expect(readinessLabel(target),'1 of 3 positions filled');
    expect(readinessLabel(d.coverage('same')),'All 1 position filled');
    expect(readinessLabel(d.coverage('later')),'No role requirements set');
  });
  test('reminders are personal, nondeclined and calendar-day based',(){
    final d=fixture(user:'viewer');
    expect(d.reminders(DateTime(2026,12,17,23)).map((a)=>a.id).toSet(),{'2','3','6'});
    expect(d.reminders(DateTime(2026,12,21)),isEmpty);
    expect(fixture().reminders(DateTime(2026,12,18)),isEmpty);
    expect(d.rehearsalReminders(DateTime(2026,12,18)).map((r)=>r.id),['r2','r1']);
    expect(fixture().rehearsalReminders(DateTime(2026,12,18)),isEmpty);
  });
  test('template summary preserves repeated song occurrences; inbox tracks unread',(){
    final d=fixture();
    expect(d.templates.single.songCount,3);
    expect(d.templates.single.roleCount,2);
    expect(d.unread,1);
    expect(d.notifications.first.isRead,isFalse);
  });
  test('availability compares calendar days; rehearsal order includes time',(){
    final d=fixture();
    expect(d.availabilityOn('viewer',DateTime(2026,12,20,22)),'unavailable');
    expect(d.availabilityOn('viewer',DateTime(2026,12,21)),isNull);
    expect(d.rehearsalsFor('target').map((r)=>r.id),['r2','r1']);
    final draft=RehearsalDraft(name:' Practice ',date:DateTime(2026,12,19,22),time:'18:00:00',location:' Hall ');
    expect(draft.toValues(),{'name':'Practice','rehearsal_date':'2026-12-19','rehearsal_time':'18:00:00','location':'Hall'});
  });
}
