import 'package:flutter/material.dart';

import 'cue_dialogs.dart';
import 'package:flutter/services.dart';
import 'package:printing/printing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'service_flow_data.dart';
import 'cuemap_design.dart';
import 'service_flow_pdf.dart';
import 'service_plan.dart' show serviceSongIds, parseServiceDate, serviceDateKey;

IconData flowIcon(String kind)=>switch(kind){
  'song'=>Icons.music_note_outlined,'prayer'=>Icons.favorite_border,'reading'=>Icons.menu_book_outlined,
  'welcome'=>Icons.waving_hand_outlined,'message'=>Icons.mic_none,'announcement'=>Icons.campaign_outlined,
  'offering'=>Icons.volunteer_activism_outlined,'communion'=>Icons.restaurant_outlined,
  'transition'=>Icons.swap_horiz,_=>Icons.event_note_outlined,
};

class ServiceFlowPage extends StatefulWidget{
  const ServiceFlowPage({super.key,required this.teamId,required this.serviceId,required this.editable});
  final String teamId,serviceId;
  final bool editable;
  @override State<ServiceFlowPage> createState()=>_ServiceFlowState();
}

class _ServiceFlowState extends State<ServiceFlowPage>{
  final db=Supabase.instance.client;
  List<FlowItem> items=[];
  Map<String,String> names={};
  String serviceName='',date='',serviceRevision='',baseline='';
  int? flowRevision,startMinute;
  String? error,saveError;
  bool loading=true,busy=false,leaveDialog=false,allowPop=false,reconciled=false;
  bool get dirty=>widget.editable&&!loading&&error==null&&(reconciled||baseline!=flowSignature(items,startMinute));
  bool get usable=>!loading&&error==null;

  @override void initState(){super.initState();load();}
  Future<void> load() async {
    setState((){loading=true;error=null;saveError=null;});
    try{
      final uid=db.auth.currentUser?.id;
      if(uid==null)throw StateError('Sign in again.');
      final service=await db.from('setlists').select('id,name,service_date,song_ids,revision')
        .eq('id',widget.serviceId).eq('team_id',widget.teamId).single();
      final flow=await db.from('cuemap_service_flow').select('start_minute,items,revision')
        .eq('service_id',widget.serviceId).eq('team_id',widget.teamId).maybeSingle();
      final ids=serviceSongIds(service);
      final titles=<String,String>{};
      final unique=ids.toSet().toList();
      for(var from=0;from<unique.length;from+=100){
        final end=(from+100).clamp(0,unique.length).toInt();
        final rows=await db.from('roadmaps').select('id,data').eq('team_id',widget.teamId)
          .inFilter('id',unique.sublist(from,end));
        for(final row in rows){
          final song=row['data'];
          final title=song is Map?(song['title']??'').toString().trim():'';
          titles[row['id'].toString()]=title.isEmpty?'Untitled song':title;
        }
      }
      if(db.auth.currentUser?.id!=uid)throw StateError('Your session changed.');
      final previous=((flow?['items'] as List?)??[]).whereType<Map>().map(FlowItem.fromRow).toList();
      final next=reconcileFlow(previous,ids);
      if(!mounted)return;
      setState((){
        serviceName=(service['name']??'Service').toString();
        final parsed=parseServiceDate(service['service_date']);
        date=parsed==null?(service['service_date']??'').toString():serviceDateKey(parsed);
        serviceRevision=service['revision']?.toString()??'';
        flowRevision=(flow?['revision'] as num?)?.toInt();
        startMinute=(flow?['start_minute'] as num?)?.toInt();
        names=titles;items=next;reconciled=flow!=null&&!sameFlowSongs(flowSongIds(previous),ids);
        baseline=flowSignature(items,startMinute);loading=false;
      });
    }catch(e){if(mounted)setState((){error='$e';loading=false;});}
  }

  String title(FlowItem item)=>item.isSong?(names[item.songId]??'Unavailable song'):item.title;
  void message(String text){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(text)));}
  void change(VoidCallback action){
    if(widget.editable&&usable&&!busy&&mounted)setState((){action();saveError=null;});
  }

  Future<bool> save() async {
    if(!widget.editable||!usable||busy)return false;
    if(!dirty&&flowRevision!=null)return true;
    FocusManager.instance.primaryFocus?.unfocus();
    setState((){busy=true;saveError=null;});
    try{
      final result=await db.rpc('cuemap_save_service_flow',params:{
        'p_service':widget.serviceId,'p_service_revision':serviceRevision,'p_flow_revision':flowRevision,
        'p_start_minute':startMinute,'p_items':items.map((i)=>i.toRow()).toList(),
      });
      if(!mounted)return false;
      final row=Map<String,dynamic>.from(result as Map);
      setState((){
        serviceRevision=row['service_revision'].toString();
        flowRevision=(row['flow_revision'] as num).toInt();
        baseline=flowSignature(items,startMinute);reconciled=false;
      });
      message('Service flow saved to team.');
      return true;
    }catch(e){if(mounted)setState(()=>saveError='$e');return false;}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> leave() async {
    if(busy||leaveDialog||!mounted)return;
    if(!dirty){Navigator.of(context).pop();return;}
    leaveDialog=true;
    final action=await showDialog<String>(context:context,builder:(ctx)=>CueDialog(
      title:const Text('Unsaved service flow'), icon: Icons.edit_note_rounded,
      content:const Text('Save the shared flow before leaving, or keep the previously saved version.'),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(ctx,'keep'),child:const Text('Keep editing')),
        TextButton(onPressed:()=>Navigator.pop(ctx,'discard'),child:const Text('Discard')),
        FilledButton(onPressed:()=>Navigator.pop(ctx,'save'),child:const Text('Save and leave')),
      ],
    ));
    leaveDialog=false;
    if(!mounted||action==null||action=='keep')return;
    if(action=='save'&&!await save())return;
    if(mounted){
      setState(()=>allowPop=true);
      WidgetsBinding.instance.addPostFrameCallback((_){if(mounted&&ModalRoute.of(context)?.isCurrent==true)Navigator.of(context).pop();});
    }
  }
  Future<void> chooseStart() async {
    final current=startMinute??10*60;
    final time=await showTimePicker(context:context,initialTime:TimeOfDay(hour:current~/60,minute:current%60));
    if(time!=null)change(()=>startMinute=time.hour*60+time.minute);
  }
  Future<void> edit([FlowItem? existing]) async {
    if(!widget.editable||busy)return;
    if(existing==null&&items.length>=150){message('The maximum is 150 flow items.');return;}
    final result=await showDialog<_FlowEditResult>(context:context,builder:(_)=>_FlowItemDialog(
      item:existing,songTitle:existing==null?null:title(existing),
    ));
    if(result==null)return;
    change((){
      if(existing==null){if(result.item!=null)items=[...items,result.item!];}
      else{
        final index=items.indexWhere((i)=>i.id==existing.id);
        if(index<0)return;
        items=List.of(items);
        if(result.remove&&!existing.isSong){items.removeAt(index);}
        else if(result.item!=null){items[index]=result.item!;}
      }
    });
  }
  /// Reuse another saved flow without changing this service's song order.
  /// Copying creates a reviewable draft; it never modifies the source.
  Future<void> copyPrevious() async {
    if(!widget.editable||!usable||busy)return;
    setState(()=>busy=true);
    try{
      final uid=db.auth.currentUser?.id;
      final flows=await db.from('cuemap_service_flow').select('service_id,updated_at')
        .eq('team_id',widget.teamId).neq('service_id',widget.serviceId)
        .order('updated_at',ascending:false).limit(40);
      if(!mounted||db.auth.currentUser?.id!=uid)return;
      final ids=flows.map((r)=>r['service_id'].toString()).toList();
      if(ids.isEmpty){message('No other saved service flows in this team.');return;}
      final services=await db.from('setlists').select('id,name,service_date')
        .eq('team_id',widget.teamId).inFilter('id',ids);
      if(!mounted||db.auth.currentUser?.id!=uid)return;
      final byId={for(final row in services)row['id'].toString():row};
      final source=await showDialog<String>(context:context,builder:(ctx)=>CueDialog(
        title:const Text('Copy another service flow'), icon: Icons.copy_all_outlined,
        content:SizedBox(width:470,child:SingleChildScrollView(child:Column(
          mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
            const Text('Replaces the current draft moments, timings and cues. Your current song order stays unchanged. Review before saving.'),
            const SizedBox(height:12),
            for(final id in ids)
              if(byId[id]!=null)ListTile(
                leading:const Icon(Icons.copy_all_outlined),
                title:Text('${byId[id]!['name']}'),
                subtitle:Text('${byId[id]!['service_date']}'),
                trailing:const Icon(Icons.chevron_right),onTap:()=>Navigator.pop(ctx,id),
              ),
          ],
        ))),
        actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancel'))],
      ));
      if(source==null||!mounted||db.auth.currentUser?.id!=uid)return;
      final row=await db.from('cuemap_service_flow').select('items,start_minute')
        .eq('team_id',widget.teamId).eq('service_id',source).single();
      if(!mounted||db.auth.currentUser?.id!=uid)return;
      final previous=((row['items'] as List?)??[]).whereType<Map>().map(FlowItem.fromRow).toList();
      final next=reconcileFlow(previous,flowSongIds(items));
      if(next.length>150){message('The copied flow would exceed 150 items.');return;}
      setState((){
        items=next;
        startMinute=(row['start_minute'] as num?)?.toInt();
        saveError=null;
      });
      message('Flow copied as a draft. Review and save.');
    }catch(e){message('Could not copy the previous flow: $e');}
    finally{if(mounted)setState(()=>busy=false);}
  }

  Future<void> copy() async {
    final clock=flowStartTimes(items,startMinute);
    final lines=['$serviceName | $date',flowDurationSummary(items),
      for(var i=0;i<items.length;i++)
        '${i+1}. ${clock[i]==null?'--':formatFlowTime(clock[i]!)} | ${title(items[i])} | ${items[i].kindLabel} | ${items[i].durationMinutes==null?'untimed':'${items[i].durationMinutes} min'}'
        '${items[i].lead.isEmpty?'':' | Lead: ${items[i].lead}'}${items[i].cue.isEmpty?'':'\n${items[i].cue}'}',
    ];
    try{await Clipboard.setData(ClipboardData(text:lines.join('\n\n')));message('Flow copied.');}
    catch(e){message('Could not copy flow: $e');}
  }
  Future<void> export() async {
    if(!usable||busy)return;
    setState(()=>busy=true);
    try{
      final bytes=await buildFlowRunSheet(name:serviceName,serviceDate:date,items:List.of(items),startMinute:startMinute,
        songNames:Map.of(names),draft:dirty||reconciled||flowRevision==null);
      final filename=serviceName.replaceAll(RegExp(r'[\\/:*?"<>|]'),'-');
      if(mounted)await Printing.sharePdf(bytes:bytes,filename:'$date-$filename-run-sheet.pdf');
    }catch(e){message('Could not export run sheet: $e');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  void run(){
    if(items.isEmpty||busy)return;
    Navigator.of(context).push(MaterialPageRoute(builder:(_)=>_RunFlowPage(
      name:serviceName,items:List.unmodifiable(items),names:Map.unmodifiable(names),start:startMinute,draft:dirty||reconciled||flowRevision==null,
    )));
  }

  Widget overview(){
    final colors=Theme.of(context).colorScheme;
    final theme=Theme.of(context).textTheme;
    final count=items.where((i)=>!i.isSong).length;
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      WorkspaceHeading(serviceName,large:true,subtitle:date),
      const SizedBox(height:12),
      Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Wrap(spacing:16,runSpacing:12,crossAxisAlignment:WrapCrossAlignment.center,children:[
          Row(mainAxisSize:MainAxisSize.min,children:[Icon(Icons.schedule,color:colors.primary),const SizedBox(width:8),
            Text(startMinute==null?'Start time not set':formatFlowTime(startMinute!),style:theme.titleMedium)]),
          if(widget.editable)OutlinedButton.icon(onPressed:busy?null:chooseStart,icon:const Icon(Icons.calendar_today_outlined),label:const Text('Set start time')),
          if(widget.editable&&startMinute!=null)TextButton(onPressed:busy?null:()=>change(()=>startMinute=null),child:const Text('Clear')),
        ]),
        const SizedBox(height:10),
        Text('${items.length-count} songs · $count other moments · ${flowDurationSummary(items)}',style:theme.bodyMedium),
        if(widget.editable)Text('Add/remove songs in the setlist. Reorder all moments here.',style:theme.bodySmall),
      ]))),
      if(reconciled)Card(child:Padding(padding:const EdgeInsets.all(14),child:Text(
        widget.editable?'The setlist changed since this flow was saved. The latest songs are shown in the existing song slots. Review and save the flow.'
        :'The setlist changed since this flow was saved. The latest songs are shown in the existing song slots.',
        style:TextStyle(color:colors.tertiary),
      ))),
      if(saveError!=null)Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text('Save failed — draft kept',style:TextStyle(color:colors.error,fontWeight:FontWeight.bold)),
        Text(saveError!),
      ]))),
      const SizedBox(height:8),
      Wrap(spacing:8,runSpacing:8,children:[
        if(widget.editable)FilledButton.icon(onPressed:busy?null:()=>edit(),icon:const Icon(Icons.add),label:const Text('Add moment')),
        if(widget.editable)OutlinedButton.icon(onPressed:busy?null:copyPrevious,icon:const Icon(Icons.copy_all_outlined),label:const Text('Copy previous flow')),
        OutlinedButton.icon(onPressed:items.isEmpty||busy?null:run,icon:const Icon(Icons.play_arrow),label:Text(dirty?'Preview flow':'Run flow')),
        OutlinedButton.icon(onPressed:busy?null:export,icon:const Icon(Icons.picture_as_pdf),label:const Text('Export run sheet')),
        TextButton.icon(onPressed:busy?null:copy,icon:const Icon(Icons.content_copy),label:const Text('Copy flow')),
      ]),
      const SizedBox(height:8),
      if(widget.editable)Text(dirty?'Unsaved changes':flowRevision==null?'No shared flow saved yet':'Saved to team',
        style:TextStyle(color:dirty?colors.tertiary:colors.primary,fontWeight:FontWeight.w600))
      else const Text('View-only access'),
      const SizedBox(height:12),
    ]);
  }
  Widget itemCard(int index,List<int?> clock){
    final item=items[index];
    final colors=Theme.of(context).colorScheme;
    return Card(
      key:ValueKey(item.id),clipBehavior:Clip.antiAlias,
      child:InkWell(onTap:widget.editable?()=>edit(item):null,child:Padding(padding:const EdgeInsets.all(12),child:Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Container(width:46,height:46,decoration:BoxDecoration(
          color:item.isSong?colors.primaryContainer:colors.secondaryContainer,borderRadius:BorderRadius.circular(12)),
          child:Icon(flowIcon(item.kind),color:item.isSong?colors.onPrimaryContainer:colors.onSecondaryContainer)),
        const SizedBox(width:12),
        Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text('${index+1}. ${title(item)}',style:Theme.of(context).textTheme.titleMedium),
          const SizedBox(height:4),Text([
            item.kindLabel,if(clock[index]!=null)formatFlowTime(clock[index]!),
            item.durationMinutes==null?'Untimed':'${item.durationMinutes} min',
            if(item.lead.isNotEmpty)item.lead,
          ].join(' · '),style:Theme.of(context).textTheme.bodySmall),
          if(item.cue.isNotEmpty)...[const SizedBox(height:7),Text(item.cue)],
        ])),
        if(widget.editable)Column(mainAxisSize:MainAxisSize.min,children:[
          ReorderableDragStartListener(index:index,child:const Padding(padding:EdgeInsets.all(8),child:Icon(Icons.drag_handle))),
          IconButton(tooltip:'Move up',visualDensity:VisualDensity.compact,
            onPressed:index==0?null:()=>change(()=>items=reorderFlow(items,index,index-1)),icon:const Icon(Icons.keyboard_arrow_up)),
          IconButton(tooltip:'Move down',visualDensity:VisualDensity.compact,
            onPressed:index==items.length-1?null:()=>change(()=>items=reorderFlow(items,index,index+2)),icon:const Icon(Icons.keyboard_arrow_down)),
        ]),
      ]))),
    );
  }
  @override Widget build(BuildContext context){
    final clock=flowStartTimes(items,startMinute);
    final scaffold=Scaffold(
      appBar:AppBar(leading:BackButton(onPressed:leave),title:const Text('Service flow'),actions:[
        if(widget.editable&&usable)TextButton(onPressed:busy||(!dirty&&flowRevision!=null)?null:save,
          child:Text(busy?'Please wait…':'Save flow')),
      ]),
      body:loading?const CueMapLoading(label: 'Loading service flow…'):error!=null
      ?Center(child:Padding(padding:const EdgeInsets.all(20),child:Column(mainAxisSize:MainAxisSize.min,children:[
        const Text('Could not open service flow'),Text(error!,textAlign:TextAlign.center),
        const Text('Check your connection and Phase 16 migration.'),TextButton(onPressed:load,child:const Text('Retry')),
      ])))
      :Column(children:[
        if(busy)const LinearProgressIndicator(minHeight:3),
        Expanded(child:Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:1280),child:AbsorbPointer(
          absorbing:busy,child:ReorderableListView.builder(
            padding:const EdgeInsets.fromLTRB(20,24,20,32),
            buildDefaultDragHandles:false,itemCount:items.length,
            header:overview(),
            footer:items.isEmpty?const Padding(padding:EdgeInsets.all(20),child:Text('No songs or service moments yet.',textAlign:TextAlign.center)):null,
            onReorder:(from,to)=>change(()=>items=reorderFlow(items,from,to)),
            itemBuilder:(context,index)=>itemCard(index,clock),
          ),
        )))),
      ]),
    );
    return PopScope<Object?>(canPop:allowPop||(!busy&&!dirty),onPopInvokedWithResult:(didPop,_){if(!didPop)leave();},child:scaffold);
  }
}

class _FlowEditResult{
  const _FlowEditResult({this.item,this.remove=false});
  final FlowItem? item;
  final bool remove;
}
class _FlowItemDialog extends StatefulWidget{
  const _FlowItemDialog({this.item,this.songTitle});
  final FlowItem? item;
  final String? songTitle;
  @override State<_FlowItemDialog> createState()=>_FlowItemDialogState();
}
class _FlowItemDialogState extends State<_FlowItemDialog>{
  late String kind=widget.item?.kind??'welcome';
  late final title=TextEditingController(text:widget.item?.title??flowKinds[kind]);
  late final lead=TextEditingController(text:widget.item?.lead??'');
  late final cue=TextEditingController(text:widget.item?.cue??'');
  late final duration=TextEditingController(text:widget.item?.durationMinutes?.toString()??'');
  bool get song=>widget.item?.isSong==true;
  @override void dispose(){title.dispose();lead.dispose();cue.dispose();duration.dispose();super.dispose();}
  @override Widget build(BuildContext context){
    final minutes=int.tryParse(duration.text.trim());
    final valid=(song||title.text.trim().isNotEmpty)&&
      (duration.text.trim().isEmpty||(minutes!=null&&minutes>=0&&minutes<=360));
    return CueDialog(
      title:Text(song?widget.songTitle??'Song':widget.item==null?'Add service moment':'Edit service moment'),
      content:SizedBox(width:450,child:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        if(!song)...[
          DropdownButtonFormField<String>(initialValue:kind,isExpanded:true,decoration:const InputDecoration(labelText:'Moment type'),
            items:[for(final e in flowKinds.entries)if(e.key!='song')DropdownMenuItem(value:e.key,child:Text(e.value))],
            onChanged:(v){if(v!=null)setState((){if(title.text.trim()==flowKinds[kind])title.text=flowKinds[v]!;kind=v;});}),
          const SizedBox(height:12),
          TextField(controller:title,maxLength:120,onChanged:(_)=>setState((){}),decoration:const InputDecoration(labelText:'Title')),
        ],
        TextField(controller:lead,maxLength:80,decoration:const InputDecoration(labelText:'Lead / responsible person (optional)')),
        TextField(controller:duration,keyboardType:TextInputType.number,onChanged:(_)=>setState((){}),
          decoration:const InputDecoration(labelText:'Duration in minutes (optional)',helperText:'Leave blank when unknown; 0–360')),
        const SizedBox(height:12),
        TextField(controller:cue,minLines:2,maxLines:4,maxLength:300,
          decoration:const InputDecoration(labelText:'Shared instructions / cue (optional)')),
      ]))),
      actions:[
        if(widget.item!=null&&!song)TextButton(onPressed:()=>Navigator.pop(context,const _FlowEditResult(remove:true)),
          child:Text('Remove',style:TextStyle(color:Theme.of(context).colorScheme.error))),
        TextButton(onPressed:()=>Navigator.pop(context),child:const Text('Cancel')),
        FilledButton(onPressed:!valid?null:(){
          final base=widget.item??FlowItem(id:newFlowId(),kind:kind);
          Navigator.pop(context,_FlowEditResult(item:base.edit(kind:kind,title:title.text,lead:lead.text,cue:cue.text,durationMinutes:minutes)));
        },child:const Text('Apply')),
      ],
    );
  }
}

class _RunFlowPage extends StatefulWidget{
  const _RunFlowPage({required this.name,required this.items,required this.names,required this.start,required this.draft});
  final String name;
  final List<FlowItem> items;
  final Map<String,String> names;
  final int? start;
  final bool draft;
  @override State<_RunFlowPage> createState()=>_RunFlowState();
}
class _RunFlowState extends State<_RunFlowPage>{
  int index=0;
  String title(FlowItem item)=>item.isSong?(widget.names[item.songId]??'Unavailable song'):item.title;
  void move(int offset){setState(()=>index=(index+offset).clamp(0,widget.items.length-1).toInt());}
  @override Widget build(BuildContext context){
    final item=widget.items[index];
    final clock=flowStartTimes(widget.items,widget.start);
    final theme=ThemeData.dark(useMaterial3:true);
    return Theme(data:theme,child:Scaffold(
      backgroundColor:const Color(0xff171c24),
      appBar:AppBar(backgroundColor:const Color(0xff202630),foregroundColor:Colors.white,title:Text(widget.draft?'Flow preview':'Service run view')),
      body:SafeArea(child:Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:1050),child:Padding(
        padding:const EdgeInsets.all(18),
        child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          Text(widget.name,style:theme.textTheme.titleLarge),
          const SizedBox(height:8),
          LinearProgressIndicator(value:(index+1)/widget.items.length,minHeight:5),
          const SizedBox(height:12),
          Text('${index+1} / ${widget.items.length} · ${item.kindLabel}',style:theme.textTheme.titleMedium),
          Expanded(child:Card(color:const Color(0xff202c3d),child:SingleChildScrollView(padding:const EdgeInsets.all(24),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Row(children:[Icon(flowIcon(item.kind),size:32,color:const Color(0xffb4d0ff)),const SizedBox(width:12),
              Expanded(child:Text(title(item),style:theme.textTheme.headlineMedium?.copyWith(fontWeight:FontWeight.bold)))]),
            const SizedBox(height:14),
            Text([if(clock[index]!=null)formatFlowTime(clock[index]!),if(item.durationMinutes!=null)'${item.durationMinutes} min',
              if(item.lead.isNotEmpty)'Lead: ${item.lead}'].join(' · '),style:theme.textTheme.titleMedium),
            if(item.cue.isNotEmpty)...[const SizedBox(height:20),Text(item.cue,style:theme.textTheme.headlineSmall)],
            const SizedBox(height:20),
            if(index+1<widget.items.length)Text('Next: ${title(widget.items[index+1])}',style:theme.textTheme.titleMedium?.copyWith(color:const Color(0xffb4d0ff)))
            else const Text('End of service'),
          ])))),
          const SizedBox(height:12),
          Row(children:[
            Expanded(child:OutlinedButton.icon(onPressed:index==0?null:()=>move(-1),icon:const Icon(Icons.chevron_left),label:const Text('Previous'))),
            const SizedBox(width:12),
            Expanded(child:FilledButton.icon(onPressed:index==widget.items.length-1?null:()=>move(1),icon:const Icon(Icons.chevron_right),label:const Text('Next'))),
          ]),
          const SizedBox(height:8),
          Center(child:TextButton(onPressed:()=>Navigator.of(context).pop(),child:const Text('Return to service flow'))),
        ]),
      )))),
    ));
  }
}
