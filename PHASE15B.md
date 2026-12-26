# CueMap Phase 15B — Personal workspace and Home navigation hotfix

This is a small update on top of the Phase 15 source. It fixes the older
device-local personal workspace that was previously being entered as a
separate MaterialApp. The old drawer and stretched dashboard are removed.

## Installation

- Do NOT rerun SQL or reset your existing database.
- Keep the Phase 15 scheduling update and existing dependencies installed.
- Back up the current lib directory and extract this ZIP into the existing
  Flutter project on development. The archive replaces main.dart and
  account_gate.dart, includes the existing unmodified Phase 11B
  editor_history.dart dependency, and adds a focused regression test.
- Stop the old Flutter run before starting the new process.

```bash
flutter analyze lib
flutter test test/personal_navigation_test.dart
flutter run -d linux
```

## What changed

- Home > Personal roadmaps and More > Personal roadmaps open a normal route
  on the authenticated portal navigator instead of swapping out the root
  MaterialApp. The team dashboard remains mounted underneath.
- Desktop Dashboard button, phone back arrow, bottom Home destination and
  system Back all return from the personal workspace. The portal selects its
  Home tab on return. A bottom tab is not a drawer.
- A centered personal roadmap library shows searchable cards, saved counts,
  create, duplicate, delete (with confirmation) and PDF controls. The
  Roadmaps destination returns to the library even when editing.
- The personal setlist, local live preview and abbreviation settings use
  the existing CueMap theme and responsive width limits.
- Existing local storage is preserved under the same per-user preference
  keys. Personal roadmaps are stored on this device, and they are separate
  from shared worship-team songs. Existing local theme preferences still
  apply; Match app follows the portal theme.
- Shared roadmap editor, undo/redo, personal-note permissions, shared
  save safeguards, Phase 15 scheduling and Phase 13 NoTempo worship view
  remain in place. This package does not replace the scheduling or setlist
  source files and changes no backend data or grants.

## Verify before publishing

1. From the real main dashboard, open Personal roadmaps. At desktop size, it
   should be centered, with the same palette and bottom navigation. Press
   Dashboard and confirm that the Home tab opens.
2. Reenter from More, select Setlists, Live, Settings, Roadmaps, and Home.
   Check return from each page. Confirm system Back also returns Home.
3. Create a personal song and edit a cue, return Home, then reopen the
   personal library. Check that the saved song and cue remain. Confirm team
   songs still live in the main Songs tab.
4. Check the mobile layout, dark theme, local setlist selection dialogs, and
   custom section abbreviations. Canceling a dialog must keep the workspace.
5. Run the Phase 11B roadmap editor tests if installed and Phase 15 scheduling
   tests to catch regressions:
   ```bash
   flutter test test/roadmap_editor_test.dart
   flutter test test/schedule_data_test.dart
   ```

Static delimiter checks and ZIP integrity checks were performed in the
preparation environment. The Flutter SDK isn't installed there, so runtime,
widget tests, visual layout and live account navigation still require testing
on your machine. This package has not been published.
