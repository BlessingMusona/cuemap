part of 'scheduling.dart';

class _ReadinessCard extends StatelessWidget {
  const _ReadinessCard({required this.coverage,required this.canManage,required this.onAdd,required this.onEdit});
  final List<RoleCoverage> coverage;
  final bool canManage;
  final VoidCallback onAdd;
  final void Function(RoleRequirement) onEdit;
  @override Widget build(BuildContext context){
    final theme=Theme.of(context);
    final colors=theme.colorScheme;
    final needed=coverage.fold<int>(0,(sum,r)=>sum+r.requirement.needed);
    final filled=coverage.fold<int>(0,(sum,r)=>sum+r.filled);
    return Card(child:Padding(padding:const EdgeInsets.all(18),child:Column(
      crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Row(children:[
          Icon(needed>0&&filled==needed?Icons.check_circle:Icons.fact_check_outlined,color:colors.primary),
          const SizedBox(width:10),
          Expanded(child:Text('Service readiness',style:theme.textTheme.titleLarge)),
          if(canManage) IconButton(tooltip:'Add required role',onPressed:onAdd,icon:const Icon(Icons.add_circle_outline)),
        ]),
        const SizedBox(height:10),
        Text(readinessLabel(coverage),style:theme.textTheme.titleMedium),
        if(needed>0) ...[
          const SizedBox(height:10),
          LinearProgressIndicator(value:filled/needed,minHeight:7,borderRadius:BorderRadius.circular(8)),
          const SizedBox(height:12),
          for(final row in coverage)
            ListTile(
              contentPadding:EdgeInsets.zero,
              dense:true,
              leading:Icon(row.missing==0?Icons.check_circle_outline:Icons.radio_button_unchecked,color:row.missing==0?colors.primary:colors.tertiary),
              title:Text(row.requirement.role),
              subtitle:Text('${row.filled}/${row.requirement.needed} filled · ${row.pending} pending'),
              trailing:Text(row.missing==0?'Ready':'${row.missing} open',style:TextStyle(color:row.missing==0?colors.primary:colors.tertiary,fontWeight:FontWeight.w600)),
              onTap:canManage?()=>onEdit(row.requirement):null,
            ),
        ] else Text(canManage?'Add the positions your team needs for this service.':'An administrator has not set required roles yet.'),
        if(canManage) Align(alignment:Alignment.centerLeft,child:TextButton.icon(onPressed:onAdd,icon:const Icon(Icons.add),label:const Text('Add required role'))),
      ],
    )));
  }
}

class _RoleChoice {
  const _RoleChoice(this.role,this.needed);
  final String role;
  final int needed;
}
class _RoleDialog extends StatefulWidget {
  const _RoleDialog({required this.roles,this.existing});
  final List<String> roles;
  final RoleRequirement? existing;
  @override State<_RoleDialog> createState()=>_RoleDialogState();
}
class _RoleDialogState extends State<_RoleDialog>{
  late final TextEditingController role=TextEditingController(text:widget.existing?.role??'');
  late final TextEditingController needed=TextEditingController(text:'${widget.existing?.needed??1}');
  @override void dispose(){role.dispose();needed.dispose();super.dispose();}
  @override Widget build(BuildContext context){
    final count=int.tryParse(needed.text);
    final valid=role.text.trim().isNotEmpty&&role.text.trim().length<=80&&count!=null&&count>=0&&count<=30;
    return CueDialog(title:Text(widget.existing==null?'Required position':'Edit required position'),
      content:SizedBox(width:430,child:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        TextField(controller:role,readOnly:widget.existing!=null,onChanged:(_)=>setState((){}),maxLength:80,decoration:const InputDecoration(labelText:'Role',counterText:'')),
        if(widget.existing==null) Padding(padding:const EdgeInsets.symmetric(vertical:12),child:Wrap(spacing:6,runSpacing:6,children:[
          for(final r in widget.roles) ChoiceChip(label:Text(r),selected:role.text==r,onSelected:(_)=>setState(()=>role.text=r)),
        ])),
        TextField(controller:needed,onChanged:(_)=>setState((){}),keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Number needed',helperText:'0 removes this requirement; maximum 30')),
      ]))),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(context),child:const Text('Cancel')),
        FilledButton(onPressed:valid?()=>Navigator.pop(context,_RoleChoice(role.text.trim(),count)):null,child:Text(count==0?'Remove role':'Save position')),
      ]);
  }
}

Future<String?> _askName(BuildContext context,String title,String initial) async {
  var name=initial;
  return showDialog<String>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,setDialogState)=>CueDialog(
    title:Text(title),
    content:TextFormField(initialValue:initial,autofocus:true,maxLength:120,onChanged:(v)=>setDialogState(()=>name=v),
      decoration:const InputDecoration(labelText:'Template name')),
    actions:[
      TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancel')),
      FilledButton(onPressed:name.trim().isEmpty||name.trim().length>120?null:()=>Navigator.pop(ctx,name.trim()),child:const Text('Save template')),
    ],
  )));
}

class _TemplateChoice {
  const _TemplateChoice(this.name,this.date);
  final String name;
  final DateTime date;
}
class _UseTemplateDialog extends StatefulWidget {
  const _UseTemplateDialog({required this.template});
  final ScheduleTemplate template;
  @override State<_UseTemplateDialog> createState()=>_UseTemplateDialogState();
}
class _UseTemplateDialogState extends State<_UseTemplateDialog>{
  late String name=widget.template.serviceName;
  DateTime date=calendarDay(DateTime.now());
  @override Widget build(BuildContext context)=>CueDialog(
    title:Text('Use ${widget.template.name}'),
    content:SizedBox(width:420,child:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      TextFormField(initialValue:name,onChanged:(v)=>setState(()=>name=v),maxLength:120,decoration:const InputDecoration(labelText:'Service name')),
      OutlinedButton.icon(icon:const Icon(Icons.calendar_today_outlined),label:Text(_date(context,date)),onPressed:() async {
        final next=await showDatePicker(context:context,initialDate:date,firstDate:DateTime(2000),lastDate:DateTime(2200,12,31));
        if(next!=null&&mounted)setState(()=>date=next);
      }),
      const SizedBox(height:10),
      Text('${widget.template.songCount} saved songs · ${widget.template.roleCount} required roles'),
      const Text('Creates a new service. Assign musicians separately. Deleted songs are omitted.'),
    ]))),
    actions:[
      TextButton(onPressed:()=>Navigator.pop(context),child:const Text('Cancel')),
      FilledButton(onPressed:name.trim().isEmpty||name.trim().length>120?null:()=>Navigator.pop(context,_TemplateChoice(name.trim(),date)),child:const Text('Create service')),
    ],
  );
}

class _RepeatChoice{
  const _RepeatChoice(this.first,this.count,this.copyPeople,this.confirmNow);
  final DateTime first;
  final int count;
  final bool copyPeople,confirmNow;
}
class _RepeatDialog extends StatefulWidget{
  const _RepeatDialog({required this.data,required this.service});
  final ScheduleData data;
  final ScheduleService service;
  @override State<_RepeatDialog> createState()=>_RepeatDialogState();
}
class _RepeatDialogState extends State<_RepeatDialog>{
  late DateTime first;
  int count=4;
  bool copyPeople=true,confirmNow=false;
  @override void initState(){
    super.initState();
    final today=calendarDay(DateTime.now());
    final next=addCalendarDays(widget.service.date??today,7);
    first=next.isBefore(today)?addCalendarDays(today,(next.weekday-today.weekday+7)%7):next;
    if(first.isAfter(DateTime(2200,12,31)))first=today;
  }
  @override Widget build(BuildContext context){
    final data=widget.data;
    final source=widget.service;
    final dates=List.generate(count,(i)=>addCalendarDays(first,7*i));
    final roster=data.forService(source.id).where((a)=>a.status!='declined'&&data.member(a.userId)?.approved==true).toList();
    final duplicate=dates.any((d)=>data.services.any((s)=>s.date==d&&s.name.trim().toLowerCase()==source.name.trim().toLowerCase()));
    var unavailable=0,possible=0;
    if(copyPeople){
      for(final date in dates){
        for(final a in roster){
          final availability=data.availabilityOn(a.userId,date);
          if(availability=='unavailable'){unavailable++;continue;}
          if(availability=='tentative'||data.assignments.any((b)=>b.userId==a.userId&&b.status!='declined'&&data.service(b.serviceId)?.date==date))possible++;
        }
      }
    }
    final last=dates.last;
    final valid=!duplicate&&!last.isAfter(DateTime(2200,12,31));
    return CueDialog(title:const Text('Repeat weekly'), icon: Icons.event_repeat,
      content:SizedBox(width:480,child:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Text(source.name,style:Theme.of(context).textTheme.titleMedium),
        const SizedBox(height:10),
        OutlinedButton.icon(onPressed:() async {
          final d=await showDatePicker(context:context,initialDate:first,firstDate:DateTime(2000),lastDate:DateTime(2200,12,31));
          if(d!=null&&mounted)setState(()=>first=d);
        },icon:const Icon(Icons.calendar_today_outlined),label:Text('First: ${_date(context,first)}')),
        DropdownButtonFormField<int>(
          value:count,
          decoration:const InputDecoration(labelText:'Number of weekly services'),
          items:[for(var i=1;i<=12;i++)DropdownMenuItem(value:i,child:Text('$i'))],
          onChanged:(v){if(v!=null)setState(()=>count=v);},
        ),
        const SizedBox(height:10),Text('Last: ${_date(context,last)}'),
        SwitchListTile(contentPadding:EdgeInsets.zero,title:const Text('Copy assigned musicians'),subtitle:const Text('New invitations; declined or unavailable members are skipped.'),value:copyPeople,onChanged:(v)=>setState((){copyPeople=v;if(!v)confirmNow=false;})),
        if(copyPeople) SwitchListTile(contentPadding:EdgeInsets.zero,title:const Text('Confirm assignments now'),subtitle:const Text('Mark new assignments Confirmed by admin.'),value:confirmNow,onChanged:(v)=>setState(()=>confirmNow=v)),
        if(unavailable>0) Text('$unavailable unavailable role assignments will be skipped.',style:TextStyle(color:Theme.of(context).colorScheme.tertiary)),
        if(possible>0) Text('$possible role assignments have tentative availability or another service on the same day. Review the created schedules.',style:TextStyle(color:Theme.of(context).colorScheme.tertiary)),
        if(duplicate) Text('A service with this name already exists on a selected date. Change the starting date or quantity.',style:TextStyle(color:Theme.of(context).colorScheme.error)),
        const SizedBox(height:8),
        const Text('Copies songs and required positions. Rehearsals and personal responses are not copied. All dates are created together.'),
      ]))),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(context),child:const Text('Cancel')),
        FilledButton(onPressed:valid?()=>Navigator.pop(context,_RepeatChoice(first,count,copyPeople,confirmNow)):null,child:Text('Create $count ${count==1?'service':'services'}')),
      ],
    );
  }
}

class _PlanningCalendar extends StatefulWidget{
  const _PlanningCalendar({required this.data,required this.onService});
  final ScheduleData data;
  final void Function(String) onService;
  @override State<_PlanningCalendar> createState()=>_PlanningCalendarState();
}
class _PlanningCalendarState extends State<_PlanningCalendar>{
  DateTime month=monthStart(DateTime.now());
  DateTime selected=calendarDay(DateTime.now());
  void changeMonth(int offset)=>setState((){month=monthStart(month,offset);selected=month;});
  @override Widget build(BuildContext context){
    final data=widget.data;
    final colors=Theme.of(context).colorScheme;
    final local=MaterialLocalizations.of(context);
    final days=calendarCells(month);
    final counts=<DateTime,int>{};
    for(final s in data.services){final d=s.date;if(d!=null)counts[d]=(counts[d]??0)+1;}
    for(final r in data.rehearsals){final d=r.date;if(d!=null)counts[d]=(counts[d]??0)+1;}
    final services=data.services.where((s)=>s.date==selected).toList();
    final rehearsals=data.rehearsals.where((r)=>r.date==selected).toList()..sort((a,b)=>a.time.compareTo(b.time));
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(children:[
        Row(children:[
          IconButton(tooltip:'Previous month',onPressed:()=>changeMonth(-1),icon:const Icon(Icons.chevron_left)),
          Expanded(child:Text(local.formatMonthYear(month),textAlign:TextAlign.center,style:Theme.of(context).textTheme.titleMedium)),
          IconButton(tooltip:'Next month',onPressed:()=>changeMonth(1),icon:const Icon(Icons.chevron_right)),
        ]),
        Row(children:[for(final label in ['S','M','T','W','T','F','S'])Expanded(child:Center(child:Text(label,style:Theme.of(context).textTheme.labelMedium)))]),
        const SizedBox(height:8),
        for(var week=0;week<6;week++)Row(children:[
          for(var col=0;col<7;col++)Expanded(child:Builder(builder:(context){
            final d=days[week*7+col], chosen=d==selected;
            final count=counts[d]??0;
            return Tooltip(message:'${local.formatFullDate(d)} · $count events',child:InkWell(
              borderRadius:BorderRadius.circular(10),
              onTap:()=>setState((){selected=d;if(d.month!=month.month)month=monthStart(d);}),
              child:Container(
                height:54,margin:const EdgeInsets.all(2),
                decoration:BoxDecoration(borderRadius:BorderRadius.circular(10),color:chosen?colors.primaryContainer:Colors.transparent,
                  border:d==calendarDay(DateTime.now())?Border.all(color:colors.primary):null),
                child:Column(mainAxisAlignment:MainAxisAlignment.center,children:[
                  Text('${d.day}',style:TextStyle(fontWeight:chosen?FontWeight.bold:FontWeight.normal,color:chosen?colors.onPrimaryContainer:d.month!=month.month?colors.outline:colors.onSurface)),
                  if(count>0)Text('$count',style:TextStyle(fontSize:10,fontWeight:FontWeight.bold,color:chosen?colors.onPrimaryContainer:colors.primary)),
                ]),
              ),
            ));
          })),
        ]),
      ]))),
      _section(context,local.formatFullDate(selected)),
      if(services.isEmpty&&rehearsals.isEmpty)_empty('Nothing scheduled for this day.',icon:Icons.calendar_today_outlined),
      for(final s in services) Card(child:ListTile(
        onTap:()=>widget.onService(s.id),leading:const CircleAvatar(child:Icon(Icons.event_available_outlined)),title:Text(s.name),
        subtitle:Text('${readinessLabel(data.coverage(s.id))}\n${data.forService(s.id).where((a)=>a.userId==data.userId&&a.status!='declined').length} of your assignments'),
        trailing:const Icon(Icons.chevron_right),
      )),
      for(final r in rehearsals) Card(child:ListTile(
        onTap:()=>widget.onService(r.serviceId),leading:const CircleAvatar(child:Icon(Icons.schedule)),title:Text(r.name),
        subtitle:Text('${_parseTime(r.time).format(context)} · ${data.service(r.serviceId)?.name??'Service'}${r.location.isEmpty?'':' · ${r.location}'}'),
        trailing:const Icon(Icons.chevron_right),
      )),
    ]);
  }
}
