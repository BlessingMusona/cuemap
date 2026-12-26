# CueMap Phase 18 — Live Performance Studio

This incremental development update is based on the supplied CueMap source
checkpoint `3252b5cca5101f08196b7f5fcb3b5f4a938e7774` (Phase 17). It updates only
live-performance code and tests. There are no changes to the database,
authentication, permissions, song library, roadmap editor, scheduling, PDFs,
settings, dependencies, or deployment. Phase 17 SQL must already be applied
for connected live sessions, just as before.

## Install on your development branch

1. Verify that your working copy still matches the checkpoint for the files
   in this ZIP. Commit/backup any subsequent work before extracting. Do not
   replace a newer version of one of these files blindly.
2. Extract the ZIP into the project root (where `pubspec.yaml` lives), not
   into a new `lib` directory. The ZIP contains changed files only.
3. Check `git diff --check` and run:

   ```bash
   flutter analyze lib
   flutter test test/live_session_test.dart test/live_sync_test.dart test/live_worship_test.dart
   flutter run -d linux
   ```

   Then test on the actual tablets in both orientations. No new dependencies
   and no SQL migration are needed for this update.

## Using Stage View

Open either Independent live mode or a Connected live session from a saved
service. The full-screen/focus button (keyboard F on desktop) now opens Stage
View, a distraction-free layout inside the app. The original complete roadmap
remains available by pressing the same button, the back button, Escape, or F.
This is an app-level performance layout, not OS-level immersive fullscreen.

- **Current section:** large abbreviation and complete section name, shared
  instructions, bars, and song key/time if present. Long instructions scroll.
- **Next section:** exact next manual cue or next song occurrence; unavailable
  and empty arrangements remain explicit. The preview never advances the
  cursor. The final position is marked End of service, and a rehearsal repeat
  previews its first cue where appropriate.
- **Quick section jumps:** scrollable numbered section buttons follow the
  active cue. Song order is still accessible from the queue button; the existing
  previous/next song and cue controls and keyboard shortcuts remain.
- **Personal notes:** only the current song/section's user-scoped note is shown
  in Stage View. Next cues never show personal notes. Hide them with the eye
  button (or N) before sharing a display. The full roadmap retains all eligible
  per-section notes. Loading failures do not block shared cues.
- **Position bar:** each saved cue counts as a position, and a song without
  cues occupies one position. This represents where you are in the sequence,
  not proof of which cues you performed or an estimated elapsed duration.
- **Landscape:** shorter windows use a compact toolbar and performance-options
  menu; stage cards are placed side by side when space permits. Portrait
  layouts stack the current and next cards with scrollable content.
- **Connected status:** the last-confirmed field reports a device-local time of
  a successful validated server response, not a real-time heartbeat. Resuming
  the app prompts a fresh server check in addition to the existing polling and
  Realtime triggers. Leader controls are disabled while a connected write is
  awaiting confirmation. The lobby clarifies who holds broadcast control.

## Connection safety

All UI navigation still goes through the original Phase 17 cursor controller.
The original RLS, authorization checks, row revision checks and session IDs
are unchanged. A follower's manual move becomes independent. Rehearsal never
broadcasts. A detected connection loss leaves the snapshot navigable, but there
are no queued writes or automatic resumption of a paused broadcast. Reconnect
and explicitly choose Follow leader / Resume broadcast. If control transfers
or the shared session ends/restarts, Phase 17's independent/terminal logic
still applies. The lobby remains the place to transfer or end control. Closing
Stage View does not end the service. Account/access loss removes the stage and
private notes from the UI. A disconnected client cannot detect remote access
revocation until communication resumes.

## Verification checklist

- Independent mode with two songs, repeated occurrences and a missing song:
  check stage/roadmap switching, correct next preview, quick jumps, previous/next
  navigation and end of service. No cue should be created or modified by viewing.
- Check portrait phone, portrait tablet, landscape (e.g. 800 x 450), and desktop;
  adjust text size. Scroll long notes, and check no overflow or blocked controls.
- Verify a private note for the upcoming cue/song is not shown before advancing;
  hide/show the current note; sign out or invalidate the session and verify no
  cue/notes remain visible.
- With two eligible accounts, start a live session and join as a follower. Verify
  changes arrive in both layouts, the follower's manual selection remains local,
  and explicit rejoin aligns to the server. Check leader write confirmation lock,
  take-control/ending in the lobby, and loss/reconnect including app backgrounding.
- Verify the existing rehearsal timer/repeat, service flow runner, PDF exports,
  and setlist editor continue to work on the same data.

The new model and widget regression tests are included. The packaging environment
has no Flutter/Dart SDK; the Flutter analyzer, widget tests and actual device/
Supabase integration checks have not been run here. Source delimiter, diff and
archive checks are performed separately. Do not publish until the local tests
and two-device session checks pass.
