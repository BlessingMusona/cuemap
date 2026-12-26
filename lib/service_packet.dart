import 'dart:typed_data';

import 'section_types.dart';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'service_plan.dart';

/// Service cover + shared roadmap pages. Deliberately excludes personal notes.
/// The PDF uses the same section circles, boxed cues and metadata as CueMap.
Future<Uint8List> buildServicePacket({
  required ServicePlan plan,
  required List<Map<String, dynamic>> songs,
  required Map<String, String> abbreviations,
}) async {
  if (songs.length != plan.songIds.length) {
    throw ArgumentError('The service packet must include each song occurrence.');
  }
  final doc = pw.Document();
  final ink = PdfColors.black;
  final muted = PdfColors.grey700;
  final normal = pw.TextStyle(fontSize: 11, color: ink);
  final small = pw.TextStyle(fontSize: 10, color: muted);
  final date = serviceDateKey(plan.date);
  final heading = plan.name.isEmpty ? 'Untitled service' : plan.name;
  pw.Widget footer(pw.Context ctx) => pw.Row(
    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
    children: [
      pw.Expanded(child: pw.Text('$heading | $date', style: small, maxLines: 1)),
      pw.Text('Page ${ctx.pageNumber}/${ctx.pagesCount}', style: small),
    ],
  );
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.letter,
    margin: const pw.EdgeInsets.all(36),
    footer: footer,
    build: (_) => [
      pw.Text(heading, style: pw.TextStyle(fontSize: 25, fontWeight: pw.FontWeight.bold)),
      pw.SizedBox(height: 8),
      pw.Text('$date  |  ${songs.length} songs', style: normal),
      pw.SizedBox(height: 24),
      pw.Text('Service order', style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold)),
      pw.Divider(),
      if (songs.isEmpty) pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 12),
        child: pw.Text('No songs added.', style: small),
      ),
      for (var i = 0; i < songs.length; i++)
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(vertical: 9),
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.SizedBox(width: 35, child: pw.Text('${i + 1}.', style: normal)),
              pw.Expanded(child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(songTitle(songs[i]), style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
                  pw.SizedBox(height: 3),
                  pw.Text('Key: ${songs[i]['key'] ?? "-"}   Tempo: ${songs[i]['tempo'] ?? "-"}   Time: ${songs[i]['time'] ?? "-"}', style: small),
                ],
              )),
            ],
          ),
        ),
    ],
  ));
  for (var i = 0; i < songs.length; i++) {
    final song = songs[i];
    final labels = {...abbreviations, ...roadmapSectionLabels(song)};
    final sections = ((song['sections'] as List?) ?? []).whereType<Map>();
    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.letter,
      margin: const pw.EdgeInsets.all(36),
      header: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Expanded(child: pw.Text(songTitle(song), style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold))),
              pw.SizedBox(width: 10),
              pw.Text('${i + 1} / ${songs.length}', style: small),
            ],
          ),
          pw.SizedBox(height: 5),
          pw.Text('${song['artist'] ?? ""}', style: normal),
          pw.Text('Key: ${song['key'] ?? ""}    Tempo: ${song['tempo'] ?? ""}    Time: ${song['time'] ?? ""}', style: normal),
          pw.SizedBox(height: 12),
        ],
      ),
      footer: footer,
      build: (_) => [
        if (sections.isEmpty) pw.Text('No roadmap sections available.', style: normal),
        for (final section in sections)
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 5),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                pw.Container(
                  width: 29,
                  height: 29,
                  alignment: pw.Alignment.center,
                  decoration: pw.BoxDecoration(shape: pw.BoxShape.circle, border: pw.Border.all()),
                  child: pw.Text(sectionAbbreviation('${section['type']}', labels), style: const pw.TextStyle(fontSize: 9)),
                ),
                pw.SizedBox(width: 7),
                if ((section['cue'] ?? '').toString().isNotEmpty ||
                    (section['bars'] ?? '').toString().isNotEmpty)
                  pw.Expanded(
                    child: pw.Container(
                      padding: const pw.EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                      decoration: pw.BoxDecoration(
                        border: pw.Border.all(),
                        borderRadius: pw.BorderRadius.circular(8),
                      ),
                      child: pw.Text(
                        '${section['cue'] ?? ""}${(section['bars'] ?? "").toString().isEmpty ? "" : " (${section['bars']} bars)"}',
                        style: const pw.TextStyle(fontSize: 10),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        if ((song['writers'] ?? '').toString().isNotEmpty)
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 12),
            child: pw.Text('Writers: ${song['writers']}', style: small),
          ),
      ],
    ));
  }
  return doc.save();
}
