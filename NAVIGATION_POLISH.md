# CueMap Pro — Navigation polish

Apply to the working CueMap-Pro-Dialog-Update version. This is an incremental
source patch, not a full project replacement.

- Removed the three aggregate home cards and the Quick actions grid.
- Kept the permission-checked New service button, next service, upcoming agenda,
  service calendar, team links and actionable setlist preparation. The scheduling
  inbox remains on Services; songs, live worship and personal roadmaps remain
  in navigation.
- Uses a two-column planning/coordination layout on wide screens and a stacked
  layout at narrower widths. No data queries or permission rules changed.
- Theme-aware sidebar and top bar, amber active state, visible navigation
  labels, larger brand mark and pinned Settings. Click the chevron toggle to
  collapse to a 72-point icon rail. Hover shows navigation labels. Click again
  to expand. The portal retains the preference while the session is open
  (including resizing across the desktop/mobile breakpoint).
- The main toolbar groups the signed-in account and owner badge, account
  settings and sign-out. Sharing and appearance remain immediately accessible.
  Narrow layouts use compact controls. Other page app bars use matching surfaces
  and borders, keeping their existing route-specific buttons.
- The existing Navigator remains mounted, and global route navigation still
  respects modal dialogs and unsaved editor leave guards.

No new packages, SQL migrations, backend deployment or logo changes.

## Install
Back up local source modifications before extracting.

    cd ~/Desktop/Development/cuemap
    unzip -o ~/Downloads/CueMap-Pro-Navigation-Polish.zip -d .
    flutter pub get
    flutter analyze lib
    flutter test test/workspace_shell_test.dart test/workspace_topbar_test.dart test/phase20_ui_test.dart test/personal_navigation_test.dart test/cue_dialogs_test.dart
    flutter run -d linux

Check collapsed and expanded sidebar while on Home and an open service or
About page. Try the profile menu, appearance and sharing. Resize to phone
width and repeat. Flutter is not installed in the preparation environment,
so the source diff and archive integrity are checked, but run the analyzer,
tests and app on your own machine.
