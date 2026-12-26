# CueMap Pro — Workspace layout update

Apply after the Cue Wave branding update. The application ID, dependencies,
assets, backend, data access rules, team administration, and storage keys are
unchanged. No Supabase migration or function redeployment is required.

## Changes

- The desktop navigation is now mounted around the app's existing Navigator.
  It stays visible while opening About, Share, account settings, team pages,
  service plans, personal roadmaps, shared editors and live worship.
- Desktop sidebar labels and an 88-point Cue Wave mark replace the narrow
  icon-only rail. Settings remains pinned at the very bottom; the main entries
  scroll if the window is short. At widths >=760 the labeled sidebar appears;
  below that threshold the main phone layout retains the bottom navigation.
- The desktop personal workspace uses local tabs inside the global sidebar.
  The existing personal functions and autosave behavior are preserved.
- Global navigation uses Navigator.maybePop rather than forcibly removing routes.
  If a page prevents leaving (unsaved edits, a modal or live focus mode), that
  page's existing leave behavior takes precedence. After resolving it, click
  the target navigation item again if needed.
- The home dashboard expands to a wider two-column layout on large windows,
  shows actual upcoming-service and song-slot counts, has a month preview of
  upcoming service records, a next-service summary, the later-service agenda,
  useful shortcuts, worship teams and a no-songs preparation link when needed.
  The calendar starts on the first upcoming service month (or today if empty).
  Past services are deliberately not inferred from upcoming-only data.
- About and Share content are centered in the available work area, with the
  larger mark and interactive copy/share controls. Smaller windows scroll.

## Update

Back up or commit any local changes before overwriting source.

    unzip -o ~/Downloads/CueMap-Pro-Workspace-Update.zip -d .
    flutter pub get
    flutter analyze lib
    flutter test test/workspace_shell_test.dart test/phase20_ui_test.dart test/personal_navigation_test.dart
    flutter run -d linux

## Checks

Check a maximized window, a 927-pixel-wide window, and phone-width layout.
Open About and Share via Settings, and navigate back with Home on the sidebar.
Try an unsaved service editor and verify global navigation honors the prompt.
Use the calendar arrows, select a service date, and open that service.
Open Personal and use its local Roadmaps/Setlists/Live/Settings tabs.
Test light and dark mode and the live-worship layout inside the sidebar.

The source and patch archive were checked in the preparation environment;
the Flutter SDK was unavailable there. Compilation and widget tests still
need to be run locally.
