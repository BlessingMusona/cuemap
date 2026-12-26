import 'package:flutter/material.dart';

import 'cue_dialogs.dart';
import 'cuemap_design.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class PersonalNotes extends StatefulWidget {
  final String roadmapId;
  final Map<String,dynamic> song;
  final Future<void> Function(Map<String,String>) onExport;
  const PersonalNotes({super.key, required this.roadmapId, required this.song, required this.onExport});
  @override State<PersonalNotes> createState()=>_PersonalNotesState();
}
class _PersonalNotesState extends State<PersonalNotes> {
  final db=Supabase.instance.client;
  Map<String,String> notes={};
  bool busy=true, visible=true;
  String? error;
  String get uid=>db.auth.currentUser!.id;
  @override void initState(){super.initState();load();}
  Future<void> load() async {
    try {
      final rows=await db.from('personal_notes').select('section_id,body').eq('roadmap_id',widget.roadmapId).eq('user_id',uid);
      if(mounted)setState((){notes={for(final r in rows) r['section_id'] as String:r['body'] as String};busy=false;error=null;});
    }catch(e){if(mounted)setState((){error='$e';busy=false;});}
  }
  Future<void> edit(String id) async {
    String value=notes[id]??'';
    final result=await showDialog<String>(context:context,builder:(ctx)=>CueDialog(title:const Text('My personal note'), icon: Icons.edit_note_rounded,content:TextFormField(initialValue:value,maxLength:1000,maxLines:5,onChanged:(v)=>value=v,decoration:const InputDecoration(hintText:'Your own musical cues')),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(ctx,value.trim()),child:const Text('Save'))]));
    if(result==null||!mounted)return;
    setState(()=>busy=true);
    try {
      final table=db.from('personal_notes');
      if(result.isEmpty){await table.delete().eq('roadmap_id',widget.roadmapId).eq('section_id',id).eq('user_id',uid);}
      else if(notes.containsKey(id)){await table.update({'body':result}).eq('roadmap_id',widget.roadmapId).eq('section_id',id).eq('user_id',uid);}
      else {await table.insert({'roadmap_id':widget.roadmapId,'section_id':id,'user_id':uid,'body':result});}
      await load();
    }catch(e){if(mounted){setState(()=>busy=false);ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('$e')));}}
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('My personal notes'),actions:[IconButton(tooltip:visible?'Hide notes':'Show notes',onPressed:()=>setState(()=>visible=!visible),icon:Icon(visible?Icons.visibility:Icons.visibility_off)),IconButton(tooltip:'Export PDF',onPressed:busy||error!=null?null:() async {final include=await showDialog<bool>(context:context,builder:(ctx)=>CueDialog(title:const Text('Export roadmap'), icon: Icons.picture_as_pdf_outlined,content:const Text('Include your personal notes? Anyone receiving that PDF can read them.'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancel')),TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Shared cues only')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Include my notes'))]));if(include!=null)await widget.onExport(include?notes:{});},icon:const Icon(Icons.picture_as_pdf))]),body:busy?const CueMapLoading(label: 'Loading personal notes…'):error!=null?Center(child:TextButton(onPressed:(){setState(()=>busy=true);load();},child:Text('Could not load notes. Retry: $error'))):ListView(padding:const EdgeInsets.all(20),children:[Text('${widget.song['title']}',style:Theme.of(context).textTheme.headlineSmall),const Text('Notes are separate from shared cues. Team members cannot read your notes. Exceptional platform administrative access is logged.'),const SizedBox(height:16),for(final s in widget.song['sections'] as List) Card(child:ListTile(title:Text('${s['type']}'),subtitle:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text('${s['cue']??''}'),if(s['section_id']==null)const Text('Ask an editor to save this roadmap once to enable notes.'),if(visible&&notes.containsKey(s['section_id']))Text(notes[s['section_id']]!,style:const TextStyle(color:Colors.purple,fontWeight:FontWeight.w600))]),trailing:s['section_id'] is String?IconButton(tooltip:'Edit my note',onPressed:()=>edit(s['section_id'] as String),icon:const Icon(Icons.edit_note,color:Colors.purple)):null))]));
}
