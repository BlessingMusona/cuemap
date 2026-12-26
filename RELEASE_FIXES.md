# CueMap Pro — release test fixes

Based on the uploaded Flutter 3.50.1 test run (90 passing, 18 failing).

- Make account dropdown labels flexible so menu rows fit the available width.
- Replace intrinsic-size probing in the branded form dialog with a width-bounded
  Dialog. The form can scroll and the actions stay available. Preserve the
  existing branded header, optional subtitle, custom content and Navigator
  results. Account forms can still use their responsive permission picker.
- Keep the live position label readable and set its accessibility range value
  to a numeric percentage, as required by newer Flutter semantics.
- Rebuild the form after simulated text input before pressing a button that
  was previously disabled. Keep the original save, failure handling and new
  team selection expectations. Target actual menu entries and the branded
  dialog in the widget tests rather than framework-internal elements.

This package does not change account permissions, Supabase configuration,
the launch animation, or the deployment workflow. It does not skip tests.

## Verify
From the CueMap repository root, apply this archive after the refined launch
update. Then run:

    git diff --check
    flutter pub get
    flutter analyze --no-fatal-infos --no-fatal-warnings
    flutter test --reporter expanded test/workspace_topbar_test.dart test/cue_dialogs_test.dart test/team_portal_picker_test.dart test/live_worship_test.dart test/roadmap_editor_test.dart test/personal_navigation_test.dart
    flutter test --reporter expanded

The Flutter SDK was not available in the patch preparation environment; the
patch has been reviewed against the source and test log but runtime status
must be verified by running the suites above. Do not publish before tests pass.
