import 'package:flutter/material.dart';

import 'live_session.dart';

/// Read-only presentation of the same LiveSession used by the roadmap.
/// Navigation is delegated to LiveWorshipPage so all existing sync and
/// authorization rules apply equally in both layouts.
class LiveStagePanel extends StatelessWidget {
  const LiveStagePanel({
    super.key,
    required this.session,
    required this.abbreviations,
    required this.textSize,
    required this.repeat,
    required this.notesVisible,
    required this.notes,
    required this.noteStatus,
    required this.onSelectCue,
    required this.scrollController,
    required this.cueStripController,
  });

  static const _mint = Color(0xff9ce4ca);
  static const _muted = Color(0xffb3becf);
  static const _purple = Color(0xffd8b9ff);
  static const _border = Color(0xff354254);
  static const _surface = Color(0xff1b2431);
  static const _selected = Color(0xff203a39);
  static const double cueTileExtent = 112;

  final LiveSession session;
  final Map<String, String> abbreviations;
  final int textSize;
  final bool repeat;
  final bool notesVisible;
  final Map<String, String> notes;
  final Widget noteStatus;
  final ValueChanged<int>? onSelectCue;
  final ScrollController scrollController;
  final ScrollController cueStripController;

  String _label(LiveCue cue) {
    final short = abbreviations[cue.type]?.trim();
    return short == null || short.isEmpty ? cue.type : short;
  }

  String _emptyMessage(LiveSong song) => song.available
      ? 'No roadmap cues for this song.'
      : 'Roadmap unavailable. Continue to the next song when ready.';

  Widget _sectionCard(LiveStep step, {required bool current}) {
    final song = step.song;
    final cue = step.cue;
    final noteId = cue?.sectionId;
    // Never preview notes on the next card, including a repeated roadmap.
    // The parent has already scoped/cleared notes to the active signed-in song.
    final note = current && notesVisible && noteId != null && song.available
        ? notes[noteId]?.trim() : null;
    final accent = current ? _mint : _muted;
    final heading = cue == null ? (song.available ? 'No cues' : 'Unavailable') : cue.type;
    final short = cue == null ? heading : _label(cue);
    return Container(
      key: ValueKey(current ? 'stage-current' : 'stage-next'),
      padding: EdgeInsets.all(current ? 20 : 16),
      decoration: BoxDecoration(
        color: current ? _selected : _surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: current ? _mint : _border, width: current ? 2 : 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Icon(current ? Icons.play_arrow_rounded : Icons.skip_next_rounded, color: accent, size: 21),
            Text(current ? 'CURRENT SECTION' : step.repeatsSong ? 'NEXT · REPEAT' : 'NEXT SECTION',
              style: TextStyle(color: accent, fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: .9)),
            if (cue != null)
              Text('${step.cueIndex + 1}/${song.sections.length}', style: TextStyle(color: accent, fontSize: 12)),
          ]),
          const SizedBox(height: 12),
          Text(song.title, style: TextStyle(color: accent, fontSize: current ? 17 : 14, fontWeight: FontWeight.w600)),
          if (song.metadata.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(song.metadata, style: const TextStyle(color: _muted, fontSize: 13)),
          ],
          const SizedBox(height: 12),
          Semantics(header: true, child: Text(short,
            style: TextStyle(color: current ? _mint : Colors.white,
              fontSize: current ? (textSize + 12).toDouble() : (textSize + 2).toDouble(),
              height: 1.12, fontWeight: FontWeight.w800))),
          if (short != heading) ...[
            const SizedBox(height: 3),
            Text(heading, style: TextStyle(color: accent, fontSize: 16, fontWeight: FontWeight.w600)),
          ],
          if (cue != null && cue.bars.trim().isNotEmpty) ...[
            const SizedBox(height: 9),
            Text('${cue.bars} bars', style: TextStyle(color: accent, fontSize: 15, fontWeight: FontWeight.w700)),
          ],
          const SizedBox(height: 12),
          Text(cue == null ? _emptyMessage(song)
              : cue.instructions.trim().isEmpty ? 'No shared instructions' : cue.instructions,
            style: TextStyle(color: cue == null ? _muted : Colors.white,
              fontSize: (current ? textSize : (textSize - 4).clamp(16, 36)).toDouble(),
              height: 1.3, fontWeight: current ? FontWeight.w600 : FontWeight.w400)),
          if (note != null && note.isNotEmpty) ...[
            const SizedBox(height: 18),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: const Color(0xff262e42), borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xff796a97))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('MY PERSONAL NOTE', style: TextStyle(color: _purple, fontSize: 11, letterSpacing: .6, fontWeight: FontWeight.w800)),
                const SizedBox(height: 5),
                Text(note, style: TextStyle(color: _purple, fontSize: (textSize - 2).toDouble(), height: 1.3)),
              ]),
            ),
          ],
        ],
      ),
    );
  }

  Widget _endCard() => Container(
    key: const ValueKey('stage-next'),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(color: _surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: _border)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('NEXT SECTION', style: TextStyle(color: _muted, fontWeight: FontWeight.w800, fontSize: 12, letterSpacing: .9)),
      const SizedBox(height: 14),
      Text(repeat ? 'Repeat song' : 'End of service', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
      const SizedBox(height: 8),
      Text(repeat ? 'There is no additional cue to advance to.' : 'You are at the last saved position.', style: const TextStyle(color: _muted)),
    ]),
  );

  Widget _cueStrip(LiveSong song) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    const Text('Jump to section', style: TextStyle(color: _muted, fontWeight: FontWeight.w600)),
    const SizedBox(height: 8),
    SizedBox(height: 58, child: ListView.builder(
      controller: cueStripController,
      scrollDirection: Axis.horizontal,
      itemExtent: cueTileExtent,
      itemCount: song.sections.length,
      itemBuilder: (context, i) {
        final cue = song.sections[i];
        final selected = i == session.sectionIndex;
        return Padding(padding: const EdgeInsets.only(right: 8), child: Semantics(
          selected: selected,
          child: OutlinedButton(
            key: ValueKey('stage-jump-$i'),
            onPressed: onSelectCue == null ? null : () => onSelectCue!(i),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(48, 48),
              padding: const EdgeInsets.symmetric(horizontal: 5),
              foregroundColor: selected ? _mint : Colors.white,
              backgroundColor: selected ? _selected : _surface,
              side: BorderSide(color: selected ? _mint : _border),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: Text('${i + 1}  ${_label(cue)}', maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center),
          ),
        ));
      },
    )),
  ]);

  @override
  Widget build(BuildContext context) {
    final current = session.currentStep;
    if (current == null) return const Center(child: Text('No songs in this service.'));
    final next = session.previewNext(repeat: repeat);
    return LayoutBuilder(builder: (context, box) {
      final split = box.maxWidth >= 650;
      final currentCard = _sectionCard(current, current: true);
      final nextCard = next == null ? _endCard() : _sectionCard(next, current: false);
      return Scrollbar(controller: scrollController, child: SingleChildScrollView(
        controller: scrollController,
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 16),
        child: Center(child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1260),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (current.song.sections.isNotEmpty) ...[_cueStrip(current.song), const SizedBox(height: 12)],
            if (notesVisible) noteStatus,
            if (split)
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(flex: 3, child: currentCard), const SizedBox(width: 12), Expanded(flex: 2, child: nextCard),
              ])
            else ...[currentCard, const SizedBox(height: 12), nextCard],
          ]),
        )),
      ));
    });
  }
}
