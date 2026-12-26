# CueMap Phase 19 — Workspace redesign

Apply over the Phase 18 checkpoint. This is a presentation and navigation update;
there are no new packages, database migrations, permission changes or changes to
the live-session protocol.

## Changes
- A navy/slate and teal visual system shared by the account portal, roadmap tools,
  dialogs, forms, navigation and planning views, including light and dark themes.
- Desktop sidebar and account area on windows 960 logical pixels or wider.
  Phones and smaller tablets retain bottom navigation.
- Dashboard with a featured next service, grouped upcoming service rows,
  team access, planning shortcuts and refreshed service/song/team pages.
- Personal workspace uses adaptive navigation, compact song rows, improved
  spacing and shared headings. PDF layout and editor cue data remain intact.
- Team pages use top section switching on desktop; mobile uses bottom navigation.
- Song library has compact list rows and responsive grid, preserving search,
  sorting, duplicate and edit actions.
- Service planner, service plan, scheduling and run-sheet screens share the new
  visual hierarchy. Account settings and Owner Studio have grouped sections.
- Phase 18 live/stage views retain their dedicated high-contrast stage presentation.

## Validate locally
Run from the repository root:
```bash
git diff --check
flutter pub get
flutter analyze lib
flutter test
flutter run -d linux
```

Test at desktop, narrow desktop, portrait tablet and phone widths, with light and
dark themes. Verify existing route and save workflows, including team permission
levels, member management, account settings, personal roadmap navigation, PDFs,
service scheduling, service flow and the connected live/stage view. The patch
includes updated personal navigation regression tests and new design component
tests; Flutter/Dart were not installed in the patch-generation environment,
so these tests and runtime rendering must be verified locally before release.
