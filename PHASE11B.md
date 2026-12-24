# CueMap — Phase 11B: Arrangement workspace

This is an incremental update for Phase 10 Stable / Phase 11. It contains three
replacement/addition files in lib and two targeted Flutter tests. It does not
replace the rest of the project or modify Supabase, dependencies, auth, setlists,
personal-note access, or the PDF generator.

## Install

Keep your existing development branch and back up lib first. From the CueMap
project directory extract this ZIP directly into the project. Then:

```bash
flutter analyze lib test/editor_history_test.dart test/roadmap_editor_test.dart
flutter test test/editor_history_test.dart test/roadmap_editor_test.dart
flutter run -d linux
```

The existing Flutter template test in test/widget_test.dart may refer to an
obsolete MyApp class. Run the new test files explicitly rather than all tests.

## Changes

- Desktop: quick-add section palette at 850 logical pixels, selected-section
  inspector at 1140 logical pixels, centered PDF-style editable page.
- Phone: section builder and section properties remain available; side panels
  are hidden automatically.
- Undo/redo: up to 80 arrangement changes. Continuous typing is grouped.
  Supports song metadata, shared cue text, bars, section types, additions,
  duplicates, removals and reorder. Undo restores section IDs. History is
  in-memory for the current editor, not shared with team members.
- Desktop keyboard shortcuts: Ctrl/Cmd+S to save; Ctrl/Cmd+Z and
  Ctrl/Cmd+Shift+Z (or Ctrl+Y) for arrangement undo/redo when the workspace has
  focus. Text inputs may handle their own editing shortcuts first. Toolbar
  undo/redo buttons always operate on arrangement history.
- Shared save remains explicit: Save to team saves without leaving. The current
  roadmap ID and latest revision remain in use for additional saves. An existing
  roadmap is still protected by the revision check. Failed saves preserve the
  in-memory arrangement and offer a readable copy of its shared cues.
- Back navigation warns on unsaved shared changes. Save and leave, discard, or
  keep editing. Browser refresh, app force-quit, and crashes can still lose an
  unsaved shared draft.
- Personal notes retain the existing separate, permission-checked workflow and
  use the last saved version of the arrangement; newly added sections are
  available for notes after the team save. No personal notes are copied by
  the shared-draft recovery button.

## Acceptance checklist

1. Open an existing shared song on a wide screen. Edit a cue, undo, redo,
   reorder, edit bars, and duplicate/remove a section. Undo and redo changes.
2. Save and keep editing. Save again. Reopen from the library to verify the
   same song was updated rather than duplicated.
3. Create a new team song and save twice. Confirm only one new roadmap exists.
4. Edit then press Back; choose Keep editing. Repeat with Save and leave and
   Discard. Ensure the expected version remains in the library.
5. In two sessions open the same song. Save from the first, then attempt to
   save from the second; expect rejection, preserved cues and Copy draft.
6. Open a song as a viewer; verify no shared editing controls and verify the
   existing personal notes and PDF flow.
7. Test the responsive layout at desktop, tablet and phone widths, including
   dark theme and the keyboard displayed.

Validation in the preparation environment: ZIP and static source checks only.
Flutter/Dart, real Supabase sessions, and visual device testing were not
available. Run the supplied tests before merging or publishing.
