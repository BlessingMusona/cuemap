# CueMap — Phase 13: Live Worship Experience (no tempo)

Incremental update based on Phase 12. It replaces lib/setlists.dart, adds
lib/live_session.dart and lib/live_worship.dart, includes the unchanged
Phase 12 service helper files, and supplies two focused test files. It does
not replace the roadmap editor, account and team permissions, or PDF format.

## Use it

Open a saved team service and tap **Live worship mode**. An unsaved service
opens as a visibly labeled draft preview. The launch reads the latest shared
roadmaps and freezes the order and cues for the session.

- Dark performance view with current song title, key, time signature,
  highlighted current cue, cue numbers, bars, and next song/cue indicators.
- Wide desktop/tablet layout with clickable set order on the left. Smaller
  displays use a song-order sheet. Repeated songs are separate occurrences.
- Tap a cue to select it; previous/next cue controls move through the song, then
  into the adjacent song. Explicit previous/next song controls jump directly.
- Focus mode hides the sidebar and rehearsal panel for a larger cue area,
  retaining essential navigation and readable controls. The first Back/Esc
  exits focus mode; another returns to the service planner.
- Cue text sizes span 18–40 logical pixels. The personal-note toggle hides or
  reveals purple notes. Hide notes before projecting or sharing your screen.
- Existing Rf/Ta and the user's configured abbreviations are used.
- Rehearsal tools include a local start/pause/reset stopwatch, repeat-current-song
  cue navigation and restart-current-song. Tap tempo and BPM are removed from
  live/rehearsal mode; stored song BPM and planner/PDF data are unchanged.
- Keyboard shortcuts (when the stage workspace has keyboard focus):
  Left/Right = previous/next song; Up/Down = previous/next cue; Space = next
  cue; Home = restart song; F = focus mode; N = notes visibility; =/- = text
  size; Esc = exit focus or return to the planner. Focused buttons may handle
  Space themselves, so on-screen controls always remain available.

## Privacy and behavior

No database changes, packages or paid services are required. The performance
screen is read-only; each musician navigates independently, and no navigation,
rehearsal or display preference changes are broadcast to the worship team. It
loads only the authenticated user's existing personal notes, using both roadmap
ID and user ID filters and the existing server policies. Successful notes
loads are cached in memory for the current session only and may be refreshed.
Late responses after a song change, note hide, or session invalidation are
ignored. Signing out or changing users clears the screen and note cache.

Live launch requires access to the team library; once loaded, shared cues are
held in memory. A network failure can prevent loading uncached personal notes,
but should not block cue navigation. Reopen live mode for a new shared
arrangement snapshot. This is not persistent offline or synchronized remote
cue control. Focus mode is full-area inside the app; it does not change OS
window fullscreen or disable the device's screen lock. The stopwatch, text size and note-display options are session-local.

## Install and test

From the existing CueMap project on the development branch, back up lib and
extract the ZIP into the project. Then run:

```bash
flutter analyze lib test/live_session_test.dart test/live_worship_test.dart
flutter test test/live_session_test.dart test/live_worship_test.dart
flutter run -d linux
```

Manual acceptance checklist:

1. Open a service from the upcoming services dashboard and activate
   Live worship mode; verify song order, details, cues and Rf/Ta labels.
2. Advance through several cues, including the final cue of a song;
   go backward and jump to a repeated song via song order.
3. Toggle focus mode, notes, and text size. Test a narrow window, maximized
   window, portrait tablet and phone.
4. Verify your own purple notes appear only on corresponding cue sections.
   Quickly move between songs, hide notes while loading, and verify no stale
   notes appear. Test retry with an interrupted connection.
5. Enter rehearsal. Start/pause/reset stopwatch, repeat a
   song, and restart its first cue. Leave rehearsal and confirm no looping.
6. Check desktop keyboard shortcuts. Confirm Back first leaves focus, then
   returns to the service planner.
7. Confirm the service and arrangement revisions remain unchanged after live
   use. Verify existing service packet and single-roadmap PDF export.
8. Try as a view-only member. Then sign out or change accounts; confirm no
   previous personal notes remain visible.

Preparation validation: delimiter/interpolation checks, unchanged Phase 12
planner/supporting-source comparison, scoped-note reads and absence of live
database writes, archive integrity. Flutter and Dart are not installed in the
preparation environment. The supplied tests and device checks are not run here.
