import 'dart:convert';
import 'dart:math';

const flowKinds = <String,String>{
  'song':'Song','welcome':'Welcome','prayer':'Prayer','reading':'Scripture reading',
  'message':'Message','announcement':'Announcement','offering':'Offering',
  'communion':'Communion','transition':'Transition','other':'Other',
};

String newFlowId(){
  final r=Random.secure();
  return List.generate(16,(_)=>r.nextInt(256).toRadixString(16).padLeft(2,'0')).join();
}

class FlowItem {
  const FlowItem({required this.id,required this.kind,this.songId,
    this.title='',this.lead='',this.cue='',this.durationMinutes});
  factory FlowItem.song(String songId,{required String id})=>FlowItem(id:id,kind:'song',songId:songId);
  factory FlowItem.fromRow(Map row)=>FlowItem(
    id:row['id'].toString(),kind:row['kind'].toString(),songId:row['song_id']?.toString(),
    title:(row['title']??'').toString(),lead:(row['lead']??'').toString(),cue:(row['cue']??'').toString(),
    durationMinutes:(row['duration_minutes'] as num?)?.toInt(),
  );
  final String id,kind,title,lead,cue;
  final String? songId;
  final int? durationMinutes;
  bool get isSong=>kind=='song';
  String get kindLabel=>flowKinds[kind]??'Other';
  Map<String,dynamic> toRow()=>{'id':id,'kind':kind,'song_id':songId,'title':title,
    'lead':lead,'cue':cue,'duration_minutes':durationMinutes};
  FlowItem edit({required String kind,required String title,required String lead,required String cue,required int? durationMinutes})=>
    FlowItem(id:id,kind:isSong?'song':kind,songId:songId,title:isSong?'':title.trim(),
      lead:lead.trim(),cue:cue.trim(),durationMinutes:durationMinutes);
}

List<String> flowSongIds(Iterable<FlowItem> items)=>items.where((i)=>i.isSong).map((i)=>i.songId!).toList();
bool sameFlowSongs(List<String> a,List<String> b){
  if(a.length!=b.length)return false;
  for(var i=0;i<a.length;i++){if(a[i]!=b[i])return false;}
  return true;
}

/// Preserve non-song moments in their existing slots. Match repeated song
/// occurrences in order by ID, retaining that occurrence's timing/cues.
List<FlowItem> reconcileFlow(List<FlowItem> previous,List<String> currentSongs){
  if(sameFlowSongs(flowSongIds(previous),currentSongs))return List.of(previous);
  final bySong=<String,List<FlowItem>>{};
  for(final item in previous){
    if(item.isSong){bySong.putIfAbsent(item.songId!,()=>[]).add(item);}
  }
  final usedIds=previous.map((i)=>i.id).toSet();
  String nextId(){
    var id=newFlowId();
    while(!usedIds.add(id)){id=newFlowId();}
    return id;
  }
  final ordered=[
    for(final id in currentSongs)
      if(bySong[id]?.isNotEmpty==true)bySong[id]!.removeAt(0)
      else FlowItem.song(id,id:nextId()),
  ];
  var cursor=0;
  final output=<FlowItem>[];
  for(final item in previous){
    if(item.isSong){
      if(cursor<ordered.length)output.add(ordered[cursor++]);
    }else{output.add(item);}
  }
  output.addAll(ordered.skip(cursor));
  return output;
}

String flowSignature(List<FlowItem> items,int? startMinute)=>jsonEncode({
  'start':startMinute,'items':items.map((i)=>i.toRow()).toList(),
});

/// Unknown durations break the clock estimate; never treat them as zero.
List<int?> flowStartTimes(List<FlowItem> items,int? startMinute){
  int? clock=startMinute;
  final output=<int?>[];
  for(final item in items){
    output.add(clock);
    final duration=item.durationMinutes;
    clock=clock!=null&&duration!=null?clock+duration:null;
  }
  return output;
}

String formatFlowTime(int minute){
  final day=minute~/1440;
  final hour=(minute%1440)~/60, mins=minute%60;
  final suffix=hour>=12?'PM':'AM';
  final display=hour%12==0?12:hour%12;
  return '$display:${mins.toString().padLeft(2,'0')} $suffix${day==0?'':' (+${day}d)'}';
}
int knownFlowMinutes(List<FlowItem> items)=>items.fold(0,(sum,i)=>sum+(i.durationMinutes??0));
int untimedFlowItems(List<FlowItem> items)=>items.where((i)=>i.durationMinutes==null).length;
String flowDurationSummary(List<FlowItem> items){
  final known=knownFlowMinutes(items), unknown=untimedFlowItems(items);
  if(unknown==0)return '$known min scheduled';
  return '$known min planned · $unknown untimed';
}

List<FlowItem> reorderFlow(List<FlowItem> items,int from,int to){
  final copy=List<FlowItem>.of(items);
  if(from<0||from>=copy.length||to<0||to>copy.length)return copy;
  if(to>from)to--;
  copy.insert(to,copy.removeAt(from));
  return copy;
}
