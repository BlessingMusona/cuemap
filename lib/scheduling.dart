import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'schedule_data.dart';
import 'schedule_repository.dart';
import 'service_plan.dart' show addCalendarDays,calendarDay,monthStart,calendarCells;
import 'setlists.dart' show openTeamService;

part 'planning_widgets.dart';

String _date(BuildContext context, DateTime? day) =>
    day == null ? 'Date unavailable' : MaterialLocalizations.of(context).formatFullDate(day);

TimeOfDay _parseTime(String value) {
  final parts = value.split(':');
  return TimeOfDay(
    hour: (int.tryParse(parts.first) ?? 18).clamp(0,23).toInt(),
    minute: (parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0).clamp(0,59).toInt(),
  );
}

String _timeKey(TimeOfDay time) => '${time.hour.toString().padLeft(2,'0')}:${time.minute.toString().padLeft(2,'0')}:00';

class _Status extends StatelessWidget {
  const _Status(this.status);
  final String? status;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final positive = status == 'accepted' || status == 'confirmed' || status == 'available';
    final negative = status == 'declined' || status == 'unavailable';
    final waiting = status == 'pending' || status == 'tentative';
    final tint = positive ? colors.primaryContainer
        : negative ? colors.errorContainer
        : waiting ? colors.tertiaryContainer : colors.surfaceContainerHighest;
    final ink = positive ? colors.onPrimaryContainer
        : negative ? colors.onErrorContainer
        : waiting ? colors.onTertiaryContainer : colors.onSurfaceVariant;
    return Container(
      decoration: BoxDecoration(color:tint,borderRadius:BorderRadius.circular(8)),
      padding: const EdgeInsets.symmetric(horizontal:10,vertical:5),
      child: Text(status == null ? 'Not submitted' : scheduleStatus(status!),
        style: TextStyle(color:ink,fontSize:12,fontWeight:FontWeight.w600)),
    );
  }
}

Widget _section(BuildContext context,String title) => Padding(
  padding:const EdgeInsets.only(top:20,bottom:8),
  child:Text(title,style:Theme.of(context).textTheme.titleLarge),
);

Widget _empty(String text, {IconData icon = Icons.event_available_outlined}) => Card(
  child:Padding(
    padding:const EdgeInsets.all(24),
    child:Column(children:[Icon(icon,size:32),const SizedBox(height:8),Text(text,textAlign:TextAlign.center)]),
  ),
);

Future<bool> _confirm(BuildContext context,String title,String text,String action) async =>
    await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      title:Text(title),content:Text(text),actions:[
        TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),
        FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:Text(action)),
      ],
    )) == true;

abstract class _ScheduleScreen<T extends StatefulWidget> extends State<T> {
  String get teamId;
  final repository = ScheduleRepository(Supabase.instance.client);
  late Future<ScheduleData> future;
  bool busy = false;
  @override
  void initState() {
    super.initState();
    future = repository.load(teamId);
  }
  void refresh() {
    if (mounted) setState(()=>future=repository.load(teamId));
  }
  void message(String text) {
    if(mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(text)));
  }
  Future<void> perform(Future<void> Function() action,String success) async {
    if(busy || !mounted) return;
    setState(()=>busy=true);
    try {
      await action();
      if (!mounted) return;
      message(success);
      refresh();
    } catch(e) {
      message('$e');
    } finally {
      if(mounted) setState(()=>busy=false);
    }
  }
  Future<void> open(Widget page) async {
    await Navigator.of(context).push(MaterialPageRoute(builder:(_)=>page));
    refresh();
  }
  Widget screen(String title, Widget Function(ScheduleData) content) => Scaffold(
    appBar:AppBar(title:Text(title),actions:[
      IconButton(tooltip:'Refresh schedule',onPressed:busy?null:refresh,icon:const Icon(Icons.refresh)),
    ]),
    body:FutureBuilder<ScheduleData>(
      future:future,
      builder:(context,snap){
        if(snap.connectionState!=ConnectionState.done) return const Center(child:CircularProgressIndicator());
        if(snap.hasError){
          final error = '${snap.error}';
          return Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:540),child:Padding(
            padding:const EdgeInsets.all(24),child:Column(mainAxisSize:MainAxisSize.min,children:[
              const Icon(Icons.event_busy_outlined,size:44),
              const SizedBox(height:12),Text('Scheduling could not load',style:Theme.of(context).textTheme.titleLarge),
              const SizedBox(height:8),const Text('Check your connection and team access. Ask an administrator to check that the Phase 14, 14B and Phase 15 migrations are installed.',textAlign:TextAlign.center),
              const SizedBox(height:8),Text(error,maxLines:4,overflow:TextOverflow.ellipsis,textAlign:TextAlign.center,style:Theme.of(context).textTheme.bodySmall),
              TextButton(onPressed:refresh,child:const Text('Retry')),
            ]),
          )));
        }
        final data=snap.data;
        if(data==null) return const Center(child:Text('Schedule unavailable'));
        return Column(children:[
          if(busy) const LinearProgressIndicator(minHeight:3),
          Expanded(child:Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:1120),
            child:AbsorbPointer(absorbing:busy,child:content(data)),
          ))),
        ]);
      },
    ),
  );
  Future<void> respond(ScheduleAssignment a,String response) =>
      perform(()=>repository.respond(a.id,response),'Invitation ${scheduleStatus(response).toLowerCase()}.');
}

class _InvitationCard extends StatelessWidget {
  const _InvitationCard({required this.title, required this.subtitle,required this.assignment,
    this.onRespond,this.onConfirm,this.onRemove,this.onOpen,this.warnings=const []});
  final String title,subtitle;
  final ScheduleAssignment assignment;
  final void Function(String)? onRespond;
  final VoidCallback? onConfirm,onRemove,onOpen;
  final List<String> warnings;
  @override
  Widget build(BuildContext context) => Card(
    clipBehavior:Clip.antiAlias,
    child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      ListTile(
        onTap:onOpen,
        leading:const CircleAvatar(child:Icon(Icons.music_note_outlined)),
        title:Text(title,style:Theme.of(context).textTheme.titleMedium),
        subtitle:Column(crossAxisAlignment:CrossAxisAlignment.start,mainAxisSize:MainAxisSize.min,children:[
          Text(subtitle),
          const SizedBox(height:6),
          _Status(assignment.status),
        ]),
      ),
      if(warnings.isNotEmpty)
        Padding(padding:const EdgeInsets.fromLTRB(16,0,16,8),child:Text(
          warnings.join('\n'),style:TextStyle(fontSize:12,color:Theme.of(context).colorScheme.tertiary),
        )),
      if(onRespond!=null || onConfirm!=null || onRemove!=null)
        Padding(padding:const EdgeInsets.fromLTRB(12,0,12,10),child:Wrap(
          spacing:8,runSpacing:4,alignment:WrapAlignment.end,children:[
            if(onRespond!=null) ...[
              OutlinedButton.icon(
                onPressed:assignment.status=='declined'?null:()=>onRespond!('declined'),
                icon:const Icon(Icons.close),label:const Text('Decline'),
              ),
              FilledButton.tonalIcon(
                onPressed:assignment.status=='accepted'?null:()=>onRespond!('accepted'),
                icon:const Icon(Icons.check),label:const Text('Accept'),
              ),
            ],
            if(onConfirm!=null)
              FilledButton.tonalIcon(
                onPressed:onConfirm,icon:const Icon(Icons.event_available_outlined),
                label:const Text('Confirm assignment'),
              ),
            if(onRemove!=null)
              TextButton.icon(onPressed:onRemove,icon:const Icon(Icons.person_remove_outlined),label:const Text('Remove')),
          ],
        )),
    ]),
  );
}

class TeamSchedulingPage extends StatefulWidget {
  const TeamSchedulingPage({super.key,required this.teamId,this.openInbox=false});
  final String teamId;
  final bool openInbox;
  @override State<TeamSchedulingPage> createState()=>_TeamSchedulingState();
}

class _TeamSchedulingState extends _ScheduleScreen<TeamSchedulingPage> {
  @override String get teamId=>widget.teamId;
  late int tab=widget.openInbox?4:0;
  DateTime day=calendarDay(DateTime.now());
  static const labels=['Upcoming','Calendar','My invitations','Availability','Inbox','Templates','History'];

  Future<void> chooseDate() async {
    final d=await showDatePicker(context:context,initialDate:day,firstDate:DateTime(2000),lastDate:DateTime(2200,12,31));
    if(d!=null&&mounted) setState(()=>day=calendarDay(d));
  }

  void openService(String id)=>open(ServiceSchedulingPage(teamId:teamId,serviceId:id));

  Widget serviceCard(ScheduleData data,ScheduleService s){
    final invitations=data.forService(s.id);
    final accepted=invitations.where((a)=>a.status=='accepted').length;
    final confirmed=invitations.where((a)=>a.isConfirmed).length;
    final waiting=invitations.where((a)=>a.status=='pending').length;
    final declined=invitations.where((a)=>a.status=='declined').length;
    final colors=Theme.of(context).colorScheme;
    final theme=Theme.of(context).textTheme;
    final coverage=data.coverage(s.id);
    Widget statusCount(String label,int count,Color tint,Color ink)=>Container(
      padding:const EdgeInsets.symmetric(horizontal:9,vertical:5),
      decoration:BoxDecoration(color:tint,borderRadius:BorderRadius.circular(8)),
      child:Text('$count $label',style:theme.labelSmall?.copyWith(color:ink,fontWeight:FontWeight.w600)),
    );
    return Card(clipBehavior:Clip.antiAlias,child:InkWell(
      onTap:()=>openService(s.id),
      child:Padding(padding:const EdgeInsets.all(14),child:Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Container(width:56,padding:const EdgeInsets.symmetric(vertical:12,horizontal:4),
          decoration:BoxDecoration(color:colors.primaryContainer,borderRadius:BorderRadius.circular(10)),
          child:Column(children:[
            Text(s.date==null?'—':'${s.date!.day}',style:theme.titleLarge?.copyWith(color:colors.onPrimaryContainer,fontWeight:FontWeight.bold)),
            Text(s.date==null?'':const ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'][s.date!.month-1],
              style:theme.labelSmall?.copyWith(color:colors.onPrimaryContainer),maxLines:1,overflow:TextOverflow.ellipsis),
          ])),
        const SizedBox(width:12),
        Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(s.name,style:theme.titleMedium),
          Text(_date(context,s.date),style:theme.bodySmall),
          const SizedBox(height:6),
          Text(readinessLabel(coverage),style:theme.bodySmall?.copyWith(fontWeight:FontWeight.w600)),
          const SizedBox(height:8),
          Wrap(spacing:5,runSpacing:5,children:[
            statusCount('accepted',accepted,colors.primaryContainer,colors.onPrimaryContainer),
            statusCount('admin confirmed',confirmed,colors.secondaryContainer,colors.onSecondaryContainer),
            statusCount('pending',waiting,colors.tertiaryContainer,colors.onTertiaryContainer),
            statusCount('declined',declined,colors.errorContainer,colors.onErrorContainer),
          ]),
        ])),
        const Icon(Icons.chevron_right),
      ])),
    ));
  }

  List<Widget> myInvitations(ScheduleData data,bool past){
    final rows=data.forMember(data.userId,past:past,now:DateTime.now());
    return [
      if(rows.isEmpty) _empty(past?'No past invitations.':'No upcoming invitations.',icon:Icons.mail_outline),
      for(final a in rows) _InvitationCard(
        title:data.service(a.serviceId)?.name??'Service',
        subtitle:'${_date(context,data.service(a.serviceId)?.date)}\n${a.role}',
        assignment:a,onRespond:past?null:(response)=>respond(a,response),
        onOpen:()=>openService(a.serviceId),
      ),
    ];
  }

  List<Widget> availabilityContent(ScheduleData data){
    final mine=data.availabilityOn(data.userId,day);
    final own=data.availability.where((a)=>a.userId==data.userId&&a.date!=null&&!a.date!.isBefore(calendarDay(DateTime.now()))).toList()
      ..sort((a,b)=>a.date!.compareTo(b.date!));
    return [
      _section(context,'My availability'),
      Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(
        crossAxisAlignment:CrossAxisAlignment.start,children:[
          OutlinedButton.icon(onPressed:chooseDate,icon:const Icon(Icons.calendar_today_outlined),label:Text(_date(context,day))),
          const SizedBox(height:10),_Status(mine),
          if(data.isMember) ...[
            const SizedBox(height:12),
            Wrap(spacing:8,runSpacing:8,children:[
              for(final status in ['available','tentative','unavailable'])
                ChoiceChip(label:Text(scheduleStatus(status)),selected:mine==status,onSelected:(_)=>
                  perform(()=>repository.availability(teamId,day,status),'Availability updated.')),
              if(mine!=null) TextButton(onPressed:()=>perform(()=>repository.availability(teamId,day,null),'Availability cleared.'),child:const Text('Clear')),
            ]),
          ] else const Text('Join this team before submitting your own availability.'),
        ],
      ))),
      if(own.isNotEmpty) ...[
        _section(context,'My upcoming availability'),
        for(final a in own) Card(child:ListTile(
          onTap:()=>setState(()=>day=a.date!),
          title:Text(_date(context,a.date)),trailing:_Status(a.status),
        )),
      ],
      if(data.canManage) ...[
        _section(context,'Team availability'),
        Text(_date(context,day),style:Theme.of(context).textTheme.bodySmall),
        for(final m in data.members.where((m)=>m.approved))
          Card(child:ListTile(title:Text(m.name),subtitle:Text(m.instruments.join(' · ')),trailing:_Status(data.availabilityOn(m.id,day)))),
      ],
    ];
  }

  Future<void> useTemplate(ScheduleTemplate template) async {
    final choice=await showDialog<_TemplateChoice>(context:context,builder:(_)=>_UseTemplateDialog(template:template));
    if(choice!=null&&mounted) {
      await perform(()=>repository.useTemplate(template.id,choice.name,choice.date),'Service created. Find it under Upcoming or Calendar.');
    }
  }

  List<Widget> templatesContent(ScheduleData data)=>[
    _section(context,'Service templates'),
    if(data.templates.isEmpty) _empty('Open a service schedule and save it as a template.',icon:Icons.copy_all_outlined),
    for(final t in data.templates) Card(child:Column(children:[
      ListTile(
        onTap:()=>useTemplate(t),
        leading:const CircleAvatar(child:Icon(Icons.copy_all_outlined)),
        title:Text(t.name),
        subtitle:Text('${t.songCount} songs · ${t.roleCount} required roles'),
        trailing:const Icon(Icons.chevron_right),
      ),
      Padding(padding:const EdgeInsets.fromLTRB(10,0,10,8),child:Align(alignment:Alignment.centerRight,child:TextButton.icon(
        onPressed:() async {
          if(await _confirm(context,'Remove template?','Existing services will not be changed.','Remove')&&mounted) {
            await perform(()=>repository.removeTemplate(t.id),'Template removed.');
          }
        },icon:const Icon(Icons.delete_outline),label:const Text('Remove template'),
      ))),
    ])),
  ];

  List<Widget> inboxContent(ScheduleData data)=>[
    _section(context,'Coming up in the next 3 days'),
    if(data.reminders(DateTime.now()).isEmpty&&data.rehearsalReminders(DateTime.now()).isEmpty)_empty('No upcoming personal assignments or rehearsals in the next three days.',icon:Icons.notifications_none),
    for(final a in data.reminders(DateTime.now())) Card(child:ListTile(
      onTap:()=>openService(a.serviceId),leading:const Icon(Icons.event_available_outlined),
      title:Text(data.service(a.serviceId)?.name??'Service'),
      subtitle:Text('${_date(context,data.service(a.serviceId)?.date)} · ${a.role}\n${scheduleStatus(a.status)}'),
      trailing:const Icon(Icons.chevron_right),
    )),
    for(final r in data.rehearsalReminders(DateTime.now())) Card(child:ListTile(
      onTap:()=>openService(r.serviceId),leading:const Icon(Icons.schedule),
      title:Text(r.name),subtitle:Text('${_date(context,r.date)} · ${_parseTime(r.time).format(context)}\n${data.service(r.serviceId)?.name??'Service'}'),
      trailing:const Icon(Icons.chevron_right),
    )),
    Wrap(alignment:WrapAlignment.spaceBetween,crossAxisAlignment:WrapCrossAlignment.center,children:[
      _section(context,'Recent notifications (latest 100)'),
      if(data.unread>0)TextButton(onPressed:()=>perform(()=>repository.markNotificationsRead(teamId),'Notifications marked read.'),child:const Text('Mark all read')),
    ]),
    if(data.notifications.isEmpty)_empty('New invitations and service changes will appear here.',icon:Icons.notifications_none),
    for(final n in data.notifications) Card(child:ListTile(
      onTap:data.service(n.serviceId)==null?null:()=>openService(n.serviceId),
      leading:Icon(n.isRead?Icons.notifications_none:Icons.notifications_active_outlined,color:n.isRead?null:Theme.of(context).colorScheme.primary),
      title:Text(n.title,style:TextStyle(fontWeight:n.isRead?FontWeight.normal:FontWeight.bold)),
      subtitle:Text('${n.detail}${n.createdAt==null?'':'\n${_date(context,n.createdAt)}'}'),
      trailing:data.service(n.serviceId)==null?null:const Icon(Icons.chevron_right),
    )),
  ];

  @override Widget build(BuildContext context)=>screen('Scheduling',(data){
    final today=calendarDay(DateTime.now());
    final upcoming=data.services.where((s)=>s.date!=null&&!s.date!.isBefore(today)).toList();
    final past=data.services.where((s)=>s.date!=null&&s.date!.isBefore(today)).toList().reversed;
    final rehearsals=data.rehearsals.where((r)=>r.date!=null&&!r.date!.isBefore(today)).toList()
      ..sort((a,b)=>a.date!.compareTo(b.date!));
    final pending=data.forMember(data.userId,past:false,now:today).where((a)=>a.status=='pending').length;
    return ListView(padding:const EdgeInsets.all(18),children:[
      Text(data.teamName,style:Theme.of(context).textTheme.headlineSmall),
      const SizedBox(height:4),Text('$pending pending ${pending==1?'invitation':'invitations'} for you'),
      const SizedBox(height:16),Wrap(spacing:8,runSpacing:8,children:[
        for(var i=0;i<labels.length;i++)
          if(i!=5||data.canManage) ChoiceChip(
            label:Text(i==4&&data.unread>0?'Inbox (${data.unread})':labels[i]),
            selected:tab==i,onSelected:(_)=>setState(()=>tab=i),
          ),
      ]),
      if(tab==0) ...[
        _section(context,'Upcoming services'),
        if(upcoming.isEmpty) _empty('No upcoming services. Create a service in the service planner first.'),
        for(final s in upcoming) serviceCard(data,s),
        _section(context,'Upcoming rehearsals'),
        if(rehearsals.isEmpty) _empty('No rehearsals scheduled.'),
        for(final r in rehearsals) Card(child:ListTile(
          onTap:()=>openService(r.serviceId),leading:const CircleAvatar(child:Icon(Icons.schedule)),
          title:Text(r.name),subtitle:Text('${_date(context,r.date)} · ${_parseTime(r.time).format(context)}\n${data.service(r.serviceId)?.name??'Service'}${r.location.isEmpty?'':' · ${r.location}'}'),
          trailing:const Icon(Icons.chevron_right),isThreeLine:true,
        )),
      ],
      if(tab==1) _PlanningCalendar(data:data,onService:openService),
      if(tab==2) ...[_section(context,'My invitations'),...myInvitations(data,false)],
      if(tab==3) ...availabilityContent(data),
      if(tab==4) ...inboxContent(data),
      if(tab==5&&data.canManage) ...templatesContent(data),
      if(tab==6) ...[
        _section(context,'My past invitations'),
        ...myInvitations(data,true),
        _section(context,'Past services'),
        if(past.isEmpty) _empty('No past services.'),
        for(final s in past) serviceCard(data,s),
      ],
    ]);
  });
}

class ServiceSchedulingPage extends StatefulWidget {
  const ServiceSchedulingPage({super.key,required this.teamId,required this.serviceId});
  final String teamId,serviceId;
  @override State<ServiceSchedulingPage> createState()=>_ServiceSchedulingState();
}

class _ServiceSchedulingState extends _ScheduleScreen<ServiceSchedulingPage> {
  @override String get teamId=>widget.teamId;

  Future<void> invite(ScheduleData data,ScheduleService service) async {
    if(!data.canManage) return;
    final picked=await showDialog<_AssignmentChoice>(context:context,builder:(_)=>_AssignDialog(data:data,service:service));
    if(picked!=null&&mounted) {
      await perform(
        ()=>repository.invite(service.id,picked.userId,picked.role,confirmNow:picked.confirmNow),
        picked.confirmNow?'Assignment confirmed by admin.':'Invitation created.',
      );
    }
  }

  Future<void> confirmAssignment(ScheduleAssignment a) async {
    if(await _confirm(context,'Confirm this assignment?',
      'This schedules the musician without waiting for a reply. It will be marked Confirmed by admin, and the musician can still accept or decline.',
      'Confirm assignment')&&mounted){
      await perform(()=>repository.confirmAssignment(a.id),'Assignment confirmed by admin.');
    }
  }

  Future<void> remove(ScheduleAssignment a) async {
    if(await _confirm(context,'Remove invitation?','This removes the role assignment and its response from this service.','Remove')&&mounted){
      await perform(()=>repository.removeAssignment(teamId,a.id),'Invitation removed.');
    }
  }

  Future<void> rehearsal(ScheduleService service,[ScheduleRehearsal? existing]) async {
    final draft=await showDialog<RehearsalDraft>(context:context,builder:(_)=>_RehearsalDialog(service:service,existing:existing));
    if(draft!=null&&mounted) await perform(()=>repository.saveRehearsal(teamId,service.id,draft,existing:existing),'Rehearsal saved.');
  }

  Future<void> removeRehearsal(ScheduleRehearsal r) async {
    if(await _confirm(context,'Remove rehearsal?','Remove ${r.name} from this service?','Remove')&&mounted){
      await perform(()=>repository.removeRehearsal(teamId,r),'Rehearsal removed.');
    }
  }

  Future<void> editRequirement(ScheduleData data,ScheduleService service,[RoleRequirement? existing]) async {
    final roles=<String>{...scheduleRoles,for(final m in data.members)...m.instruments,
      for(final a in data.forService(service.id))a.role}.toList();
    final choice=await showDialog<_RoleChoice>(context:context,builder:(_)=>_RoleDialog(roles:roles,existing:existing));
    if(choice!=null&&mounted) await perform(()=>repository.setRequiredRole(service.id,choice.role,choice.needed),'Required positions updated.');
  }

  Future<void> saveTemplate(ScheduleService service) async {
    final name=await _askName(context,'Save service template',service.name);
    if(name!=null&&mounted) await perform(()=>repository.saveTemplate(service.id,name),'Template saved. Open Scheduling > Templates to use it.');
  }

  Future<void> repeat(ScheduleData data,ScheduleService service) async {
    final choice=await showDialog<_RepeatChoice>(context:context,builder:(_)=>_RepeatDialog(data:data,service:service));
    if(choice!=null&&mounted) await perform(
      ()=>repository.repeatService(service.id,choice.first,choice.count,choice.copyPeople,choice.confirmNow),
      '${choice.count} weekly services created. Review the new schedules.',
    );
  }

  @override Widget build(BuildContext context)=>screen('Service schedule',(data){
    final service=data.service(widget.serviceId);
    if(service==null) return const Center(child:Text('This service is unavailable.'));
    final assignments=data.forService(service.id);
    final rehearsals=data.rehearsalsFor(service.id);
    final past=service.date?.isBefore(calendarDay(DateTime.now()))==true;
    final accepted=assignments.where((a)=>a.status=='accepted').length;
    final confirmed=assignments.where((a)=>a.isConfirmed).length;
    final pending=assignments.where((a)=>a.status=='pending').length;
    final declined=assignments.where((a)=>a.status=='declined').length;
    final own=data.member(data.userId);
    final editable=data.canManage||own?.permission=='editor';
    final people=Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Wrap(alignment:WrapAlignment.spaceBetween,crossAxisAlignment:WrapCrossAlignment.center,spacing:8,runSpacing:8,children:[
        Text('Assigned roles',style:Theme.of(context).textTheme.titleLarge),
        if(data.canManage) FilledButton.icon(onPressed:()=>invite(data,service),icon:const Icon(Icons.person_add_alt),label:const Text('Invite musician')),
      ]),
      const SizedBox(height:8),
      if(assignments.isEmpty) _empty('No musicians assigned yet.',icon:Icons.groups_outlined),
      for(final a in assignments) _InvitationCard(
        title:data.memberName(a.userId),subtitle:a.role,assignment:a,
        onRespond:a.userId==data.userId&&!past?(status)=>respond(a,status):null,
        onConfirm:data.canManage&&a.canConfirm?()=>confirmAssignment(a):null,
        onRemove:data.canManage?()=>remove(a):null,
        warnings:data.canManage?data.assignmentWarnings(service,a.userId):const [],
      ),
    ]);
    final rehearsalList=Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Wrap(alignment:WrapAlignment.spaceBetween,crossAxisAlignment:WrapCrossAlignment.center,spacing:8,runSpacing:8,children:[
        Text('Rehearsals',style:Theme.of(context).textTheme.titleLarge),
        if(data.canManage) OutlinedButton.icon(onPressed:()=>rehearsal(service),icon:const Icon(Icons.add),label:const Text('Add rehearsal')),
      ]),
      const SizedBox(height:8),
      if(rehearsals.isEmpty) _empty('No rehearsal scheduled.',icon:Icons.schedule),
      for(final r in rehearsals) Card(child:ListTile(
        leading:const Icon(Icons.schedule),title:Text(r.name),
        subtitle:Text('${_date(context,r.date)}\n${_parseTime(r.time).format(context)}${r.location.isEmpty?'':' · ${r.location}'} (team-local time)'),
        isThreeLine:true,
        onTap:data.canManage?()=>rehearsal(service,r):null,
        trailing:data.canManage?IconButton(tooltip:'Remove rehearsal',icon:const Icon(Icons.delete_outline),onPressed:()=>removeRehearsal(r)):null,
      )),
    ]);
    return ListView(padding:const EdgeInsets.all(18),children:[
      Text(service.name,style:Theme.of(context).textTheme.headlineSmall),
      const SizedBox(height:6),Text(_date(context,service.date)),
      const SizedBox(height:14),
      Wrap(spacing:8,runSpacing:8,children:[
        _count(context,'Accepted',accepted,Icons.check_circle_outline),
        _count(context,'Admin confirmed',confirmed,Icons.event_available_outlined),
        _count(context,'Pending',pending,Icons.hourglass_empty),
        _count(context,'Declined',declined,Icons.cancel_outlined),
      ]),
      const SizedBox(height:12),
      OutlinedButton.icon(onPressed:() async {
        await openTeamService(context,teamId,service.id,editable);
        refresh();
      },icon:const Icon(Icons.queue_music),label:const Text('Open service setlist')),
      const SizedBox(height:12),
      if(data.canManage) Wrap(spacing:8,runSpacing:8,children:[
        OutlinedButton.icon(onPressed:()=>repeat(data,service),icon:const Icon(Icons.repeat),label:const Text('Repeat weekly')),
        OutlinedButton.icon(onPressed:()=>saveTemplate(service),icon:const Icon(Icons.copy_all_outlined),label:const Text('Save template')),
      ]),
      const SizedBox(height:12),
      _ReadinessCard(coverage:data.coverage(service.id),canManage:data.canManage,
        onAdd:()=>editRequirement(data,service),onEdit:(r)=>editRequirement(data,service,r)),
      const SizedBox(height:20),
      LayoutBuilder(builder:(context,box)=>box.maxWidth>=820
        ?Row(crossAxisAlignment:CrossAxisAlignment.start,children:[Expanded(flex:3,child:people),const SizedBox(width:18),Expanded(flex:2,child:rehearsalList)])
        :Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[people,const SizedBox(height:24),rehearsalList])),
    ]);
  });

  Widget _count(BuildContext context,String label,int count,IconData icon)=>Container(
    padding:const EdgeInsets.symmetric(horizontal:14,vertical:12),decoration:BoxDecoration(
      color:Theme.of(context).colorScheme.surfaceContainerHighest,borderRadius:BorderRadius.circular(12),
    ),child:Row(mainAxisSize:MainAxisSize.min,children:[
      Icon(icon),const SizedBox(width:10),Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text('$count',style:Theme.of(context).textTheme.titleLarge),Text(label),
      ]),
    ]),
  );
}

class _AssignmentChoice {
  const _AssignmentChoice(this.userId,this.role,this.confirmNow);
  final String userId,role;
  final bool confirmNow;
}

class _AssignDialog extends StatefulWidget {
  const _AssignDialog({required this.data,required this.service});
  final ScheduleData data;
  final ScheduleService service;
  @override State<_AssignDialog> createState()=>_AssignDialogState();
}

class _AssignDialogState extends State<_AssignDialog>{
  String search='';
  ScheduleMember? picked;
  String? role;
  bool confirmNow=false;
  @override Widget build(BuildContext context){
    final data=widget.data;
    final members=data.members.where((m)=>m.approved&&'${m.name} ${m.username} ${m.instruments.join(' ')}'.toLowerCase().contains(search.trim().toLowerCase())).toList()
      ..sort((a,b)=>a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final roles=<String>{...scheduleRoles,...?picked?.instruments}.toList();
    final selected=picked;
    final duplicate=selected!=null&&role!=null&&data.alreadyAssigned(widget.service.id,selected.id,role!);
    final warnings=selected==null?<String>[]:data.assignmentWarnings(widget.service,selected.id);
    return AlertDialog(
      insetPadding:const EdgeInsets.symmetric(horizontal:12,vertical:16),
      title:const Text('Invite a musician'),
      content:SizedBox(width:520,child:SingleChildScrollView(child:Column(
        mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          TextField(onChanged:(v)=>setState(()=>search=v),decoration:const InputDecoration(prefixIcon:Icon(Icons.search),hintText:'Find team member')),
          const SizedBox(height:8),
          SizedBox(height:190,child:members.isEmpty?const Center(child:Text('No approved matching members.')):
            ListView.builder(itemCount:members.length,itemBuilder:(context,i){
              final m=members[i];
              return ListTile(
                dense:true,selected:selected?.id==m.id,
                leading:Icon(selected?.id==m.id?Icons.radio_button_checked:Icons.radio_button_unchecked),
                title:Text(m.name),subtitle:Text(m.instruments.isEmpty?'No assigned instruments':m.instruments.join(' · ')),
                onTap:()=>setState((){picked=m;role=m.instruments.isNotEmpty?m.instruments.first:null;}),
              );
            })),
          if(selected!=null) ...[
            const Divider(),
            Text(selected.name,style:Theme.of(context).textTheme.titleMedium),
            const SizedBox(height:6),
            DropdownButtonFormField<String>(
              value:role,isExpanded:true,decoration:const InputDecoration(labelText:'Service role'),
              items:[for(final r in roles) DropdownMenuItem(value:r,child:Text(r,overflow:TextOverflow.ellipsis))],
              onChanged:(v)=>setState(()=>role=v),
            ),
            if(duplicate) const Padding(padding:EdgeInsets.only(top:8),child:Text('This role is already assigned to this member.')),
            if(warnings.isNotEmpty) ...[
              const SizedBox(height:10),
              Container(
                padding:const EdgeInsets.all(12),
                decoration:BoxDecoration(color:Theme.of(context).colorScheme.tertiaryContainer,borderRadius:BorderRadius.circular(10)),
                child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                  const Text('Possible scheduling conflict',style:TextStyle(fontWeight:FontWeight.w700)),
                  for(final warning in warnings) Text(warning),
                  const Text('Service times are not recorded; you may still assign this musician.'),
                ]),
              ),
            ],
            const SizedBox(height:12),
            SwitchListTile(
              contentPadding:EdgeInsets.zero,
              value:confirmNow,
              onChanged:(v)=>setState(()=>confirmNow=v),
              title:const Text('Confirm assignment now'),
              subtitle:const Text('Skip waiting for a reply. The musician may still accept or decline.'),
            ),
          ],
        ],
      ))),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(context),child:const Text('Cancel')),
        FilledButton(
          onPressed:selected==null||role==null||duplicate?null:()=>Navigator.pop(context,_AssignmentChoice(selected.id,role!,confirmNow)),
          child:Text(confirmNow?'Confirm assignment':'Send invitation'),
        ),
      ],
    );
  }
}

class _RehearsalDialog extends StatefulWidget {
  const _RehearsalDialog({required this.service,this.existing});
  final ScheduleService service;
  final ScheduleRehearsal? existing;
  @override State<_RehearsalDialog> createState()=>_RehearsalDialogState();
}

class _RehearsalDialogState extends State<_RehearsalDialog>{
  late final TextEditingController name,location;
  late DateTime date;
  late TimeOfDay time;
  @override void initState(){
    super.initState();
    name=TextEditingController(text:widget.existing?.name??'Rehearsal');
    location=TextEditingController(text:widget.existing?.location??'');
    date=widget.existing?.date??addCalendarDays(widget.service.date??DateTime.now(),-2);
    time=widget.existing==null?const TimeOfDay(hour:18,minute:0):_parseTime(widget.existing!.time);
  }
  @override void dispose(){name.dispose();location.dispose();super.dispose();}

  Future<void> pickDate() async {
    final first=DateTime(1900),last=DateTime(2200,12,31);
    final initial=date.isBefore(first)?first:date.isAfter(last)?last:date;
    final picked=await showDatePicker(context:context,initialDate:initial,firstDate:first,lastDate:last);
    if(picked!=null&&mounted)setState(()=>date=calendarDay(picked));
  }
  Future<void> pickTime() async{
    final picked=await showTimePicker(context:context,initialTime:time);
    if(picked!=null&&mounted)setState(()=>time=picked);
  }

  @override Widget build(BuildContext context)=>AlertDialog(
    title:Text(widget.existing==null?'Add rehearsal':'Edit rehearsal'),
    content:SizedBox(width:460,child:SingleChildScrollView(child:Column(
      mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        TextField(controller:name,maxLength:120,onChanged:(_)=>setState((){}),decoration:const InputDecoration(labelText:'Rehearsal name')),
        OutlinedButton.icon(onPressed:pickDate,icon:const Icon(Icons.calendar_today_outlined),label:Text(_date(context,date))),
        const SizedBox(height:8),
        OutlinedButton.icon(onPressed:pickTime,icon:const Icon(Icons.schedule),label:Text('${time.format(context)} · Team-local time')),
        const SizedBox(height:12),
        TextField(controller:location,maxLength:200,decoration:const InputDecoration(labelText:'Location (optional)')),
      ],
    ))),
    actions:[
      TextButton(onPressed:()=>Navigator.pop(context),child:const Text('Cancel')),
      FilledButton(onPressed:name.text.trim().isEmpty?null:()=>Navigator.pop(context,RehearsalDraft(name:name.text,date:date,time:_timeKey(time),location:location.text)),child:const Text('Save rehearsal')),
    ],
  );
}

class MemberScheduleProfile extends StatefulWidget {
  const MemberScheduleProfile({super.key,required this.teamId,required this.initialMember,this.onManage});
  final String teamId;
  final Map<String,dynamic> initialMember;
  final Future<void> Function(Map<String,dynamic>)? onManage;
  @override State<MemberScheduleProfile> createState()=>_MemberScheduleProfileState();
}

class _MemberScheduleProfileState extends _ScheduleScreen<MemberScheduleProfile>{
  @override String get teamId=>widget.teamId;
  Future<void> manage(ScheduleMember? member) async {
    final callback=widget.onManage;
    if(callback==null)return;
    await callback(member==null?widget.initialMember:{
      'user_id':member.id,'permission':member.permission,'instruments':member.instruments,'profiles':member.profile,
    });
    refresh();
  }

  List<Widget> historyCards(ScheduleData data,ScheduleMember member,bool past){
    final list=data.forMember(member.id,past:past,now:DateTime.now());
    return [
      if(list.isEmpty) _empty(past?'No past invitations.':'No upcoming assignments.'),
      for(final a in list) _InvitationCard(
        title:data.service(a.serviceId)?.name??'Service',
        subtitle:'${_date(context,data.service(a.serviceId)?.date)}\n${a.role}',assignment:a,
        onRespond:!past&&a.userId==data.userId?(response)=>respond(a,response):null,
        onOpen:()=>open(ServiceSchedulingPage(teamId:teamId,serviceId:a.serviceId)),
      ),
    ];
  }

  @override Widget build(BuildContext context)=>screen('Member profile',(data){
    final member=data.member('${widget.initialMember['user_id']}');
    if(member==null)return const Center(child:Text('This member is no longer in the team.'));
    final upcoming=data.forMember(member.id,past:false,now:DateTime.now());
    final past=data.forMember(member.id,past:true,now:DateTime.now());
    final roles=member.instruments;
    return ListView(padding:const EdgeInsets.all(18),children:[
      Card(child:Padding(padding:const EdgeInsets.all(20),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Row(children:[
          CircleAvatar(radius:32,child:member.owner?const Icon(Icons.workspace_premium,color:Colors.amber,size:32):
            Text(member.name.isEmpty?'?':member.name.substring(0,1).toUpperCase(),style:const TextStyle(fontSize:26))),
          const SizedBox(width:16),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text(member.name,style:Theme.of(context).textTheme.headlineSmall),
            if(member.username.isNotEmpty)Text('@${member.username}'),
            Text('Access: ${data.permissionLabel(member)}'),
          ])),
        ]),
        const SizedBox(height:16),
        Wrap(spacing:8,runSpacing:8,children:[
          for(final r in roles) Chip(avatar:const Icon(Icons.music_note_outlined,size:16),label:Text(r)),
          if(roles.isEmpty) const Text('No instrument roles assigned'),
        ]),
        if(data.canManage&&widget.onManage!=null) ...[
          const SizedBox(height:12),OutlinedButton.icon(onPressed:()=>manage(member),icon:const Icon(Icons.admin_panel_settings_outlined),label:const Text('Manage access and roles')),
        ],
      ]))),
      _section(context,'Upcoming assignments (${upcoming.length})'),
      ...historyCards(data,member,false),
      _section(context,'Past invitations (${past.length})'),
      ...historyCards(data,member,true),
      const Padding(padding:EdgeInsets.symmetric(vertical:12),child:Text('Past invitations record responses, not verified attendance.')),
    ]);
  });
}
