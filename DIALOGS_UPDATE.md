# CueMap Pro — Dialogs and form styling

This cumulative update is based on the already-installed Cue Wave branding
release and also includes the Workspace layout update. It fixes the reported
About page compilation error: ConstrainedBox does not have a const constructor.

## What's changed

- Shared CueDialog / CueChoiceDialog: the original Flutter AlertDialog and
  SimpleDialog remain in use, with charcoal/amber headers, relevant icons,
  wave branding, rounded corners and consistent action spacing.
- Danger confirmations and successful account creation have distinct header
  accents. The existing confirmation and cancel actions are unchanged.
- Account creation has labeled icon inputs, responsive Viewer / Editor /
  Administrator cards, a clear role description, and a secure-password callout.
  The role defaults to Viewer as before. Existing username/name validation,
  approval, team membership, permission values and Edge Function calls remain.
- Existing-member editing uses the same permission cards and continues to
  prevent changing protected founder/owner access.
- The initial-password handoff still allows copying credentials and warns
  that the password will not be shown again.
- The custom sequence editor now uses the same visual header.
- The earlier persistent labeled desktop sidebar, larger logo, centered About
  page and home dashboard enhancements are retained.
- Light and dark themes use theme-aware form bodies. Long account forms scroll
  on smaller windows. The native date/time picker keeps its built-in layout.

No new package, database migration, Edge Function deployment or account changes
are required. Back up any local edits before applying the ZIP.

    unzip -o ~/Downloads/CueMap-Pro-Dialog-Update.zip -d .
    flutter pub get
    flutter analyze lib
    flutter test test/cue_dialogs_test.dart test/workspace_shell_test.dart test/phase20_ui_test.dart
    flutter run -d linux

Tests use fake team-account form values; they do not create real accounts or
contact Supabase. After local build, test open/cancel, invalid form validation,
all permissions, the existing-member screen, dialog scrolling and light/dark
modes. Test actual account creation only using an authorized test account.

The archive and source changes were verified, but Flutter SDK was not installed
in the preparation environment. Compilation and Flutter widget tests still
need to run on your laptop.
