import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'service_flow_data.dart';

/// A run sheet is distinct from the musical-roadmap service packet.
/// It contains only shared flow content, never per-musician personal notes.
Future<Uint8List> buildFlowRunSheet({
  required String name,required String serviceDate,
  required List<FlowItem> items,required int? startMinute,
  required Map<String,String> songNames,required bool draft,
}) async {
  final doc=pw.Document();
  final clock=flowStartTimes(items,startMinute);
  final accent=PdfColor.fromInt(0xff294e80);
  final main=pw.TextStyle(fontSize:10,color:PdfColors.black);
  final small=pw.TextStyle(fontSize:9,color:PdfColors.grey700);
  doc.addPage(pw.MultiPage(
    pageFormat:PdfPageFormat.letter,
    maxPages:100,
    margin:const pw.EdgeInsets.all(36),
    footer:(ctx)=>pw.Row(mainAxisAlignment:pw.MainAxisAlignment.spaceBetween,children:[
      pw.Expanded(child:pw.Text('$name | $serviceDate',style:small,maxLines:1)),
      pw.Text('Page ${ctx.pageNumber}/${ctx.pagesCount}',style:small),
    ]),
    build:(_)=>[
      pw.Text(name,style:pw.TextStyle(fontSize:23,fontWeight:pw.FontWeight.bold,color:accent)),
      pw.SizedBox(height:5),
      pw.Text('Service run sheet${draft?' - DRAFT':''} | $serviceDate',style:main),
      pw.SizedBox(height:5),
      pw.Text('${startMinute==null?'Start time not set':formatFlowTime(startMinute)} | ${flowDurationSummary(items)}',style:small),
      pw.SizedBox(height:17),
      if(items.isEmpty)pw.Text('No service moments or songs yet.',style:main),
      for(var i=0;i<items.length;i++)pw.Container(
        padding:const pw.EdgeInsets.symmetric(vertical:10,horizontal:8),
        decoration:pw.BoxDecoration(border:pw.Border(bottom:pw.BorderSide(color:PdfColors.grey300,width:.7))),
        child:pw.Row(crossAxisAlignment:pw.CrossAxisAlignment.start,children:[
          pw.Container(width:75,child:pw.Column(crossAxisAlignment:pw.CrossAxisAlignment.start,children:[
            pw.Text('${i+1}. ${clock[i]==null?'--':formatFlowTime(clock[i]!)}',style:small),
            pw.SizedBox(height:4),
            pw.Text(items[i].durationMinutes==null?'Untimed':'${items[i].durationMinutes} min',style:small),
          ])),
          pw.Expanded(child:pw.Column(crossAxisAlignment:pw.CrossAxisAlignment.start,children:[
            pw.Text(items[i].isSong?(songNames[items[i].songId]??'Unavailable song'):items[i].title,
              style:pw.TextStyle(fontSize:12,fontWeight:pw.FontWeight.bold)),
            pw.SizedBox(height:4),
            pw.Text('${items[i].kindLabel}${items[i].lead.isEmpty?'':' | Lead: ${items[i].lead}'}',style:small),
            if(items[i].cue.isNotEmpty)...[pw.SizedBox(height:4),pw.Text(items[i].cue,style:main)],
          ])),
        ]),
      ),
    ],
  ));
  return doc.save();
}
