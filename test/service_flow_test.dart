import 'package:flutter_test/flutter_test.dart';
import 'package:cuemap/service_flow_data.dart';
import 'package:cuemap/service_flow_pdf.dart';

const welcome=FlowItem(id:'welcome',kind:'welcome',title:'Welcome',lead:'Host',durationMinutes:3);
const prayer=FlowItem(id:'prayer',kind:'prayer',title:'Opening prayer',cue:'Keys underneath',durationMinutes:2);
const a1=FlowItem(id:'a1',kind:'song',songId:'a',lead:'Vocalist',durationMinutes:5);
const a2=FlowItem(id:'a2',kind:'song',songId:'a',cue:'Quiet reprise',durationMinutes:2);
const b=FlowItem(id:'b',kind:'song',songId:'b',durationMinutes:4);
const unknown=FlowItem(id:'message',kind:'message',title:'Message');

void main(){
  test('reordering moments updates canonical song occurrence order without dropping duplicates',(){
    final result=reorderFlow([welcome,a1,prayer,b,a2],3,1);
    expect(result.map((i)=>i.id),['welcome','b','a1','prayer','a2']);
    expect(flowSongIds(result),['b','a','a']);
    expect(flowSongIds(reorderFlow(result,1,5)),['a','a','b']);
  });
  test('reconcile external song edits preserves non-song slots and occurrence-specific cue metadata',(){
    final result=reconcileFlow([welcome,a1,prayer,b,a2],['a','a','c']);
    expect(result.map((i)=>i.kind),['welcome','song','prayer','song','song']);
    expect(flowSongIds(result),['a','a','c']);
    expect(result[1].id,'a1');
    expect(result[3].id,'a2');
    expect(result[3].cue,'Quiet reprise');
    expect(result[4].durationMinutes,isNull);
    expect(result.map((i)=>i.id).toSet().length,result.length);
    expect(reconcileFlow(result,['a']).map((i)=>i.id),['welcome','a1','prayer']);
  });
  test('copying a saved flow retains reusable moments and the destination song order',(){
    final copy=reconcileFlow([welcome,a1,prayer,b,a2],['b','a','c']);
    expect(flowSongIds(copy),['b','a','c']);
    expect(copy.first.title,'Welcome');
    expect(copy[1].id,'b');
    expect(copy[2].cue,'Keys underneath');
    expect(copy[3].id,'a1');
  });
  test('unknown durations stop subsequent time estimates; zero is a real duration',(){
    const transition=FlowItem(id:'t',kind:'transition',title:'Lights',durationMinutes:0);
    expect(flowStartTimes([welcome,transition,a1,unknown,prayer],600),[600,603,603,608,null]);
    expect(flowStartTimes([welcome,a1],null),[null,null]);
    expect(formatFlowTime(0),'12:00 AM');
    expect(formatFlowTime(720),'12:00 PM');
    expect(formatFlowTime(1445),'12:05 AM (+1d)');
    expect(knownFlowMinutes([welcome,a1,unknown]),8);
    expect(untimedFlowItems([welcome,a1,unknown]),1);
    expect(flowDurationSummary([welcome,unknown]),'3 min planned · 1 untimed');
  });
  test('serialization is stable and changing shared timing changes the draft signature',(){
    final item=FlowItem.fromRow(a2.toRow());
    expect(item.songId,'a');expect(item.cue,'Quiet reprise');expect(item.durationMinutes,2);
    expect(flowSignature([a2],null),flowSignature([item],null));
    expect(flowSignature([a2],null),isNot(flowSignature([a2],600)));
    final changed=item.edit(kind:'prayer',title:'Other',lead:'Host',cue:'New cue',durationMinutes:3);
    expect(changed.kind,'song');expect(changed.songId,'a');
    expect(changed.title,isEmpty);expect(changed.cue,'New cue');expect(changed.id,'a2');
  });
  test('PDF run sheet builds for repeated songs, shared moments and untimed cues',() async{
    final bytes=await buildFlowRunSheet(
      name:'Sunday service',serviceDate:'2026-12-20',
      items:[welcome,a1,prayer,b,a2,unknown],startMinute:600,
      songNames:{'a':'First song','b':'Second song'},draft:false,
    );
    expect(String.fromCharCodes(bytes.take(4)),'%PDF');
    expect(bytes.length,greaterThan(500));
  });
}
