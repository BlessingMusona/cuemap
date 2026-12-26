# CueMap Pro — Launch Motion

Incremental update for the current CueMap Pro app (following Owner Studio),
combining opening concepts 3 (Cue by Cue) and 5 (Perfect Sync).

- The finished logo and wordmark stay visibly still for 1.75 seconds after the
  first Flutter frame. The mark briefly separates before the C and five wave
  bars assemble in sequence.
- The two parts of the wordmark meet, with Pro emphasized in amber.
- The assembled mark holds briefly. The zoom is anchored at the logo center
  and dynamically scales up until the mark covers all four viewport corners,
  while gradually crossfading into the real app at its normal size.
- The hold is 1.75 seconds, the animation takes 2.25 seconds (350 ms separation
  and 1.9-second assembly), and the reveal takes 850 ms when the
  initial preferences and Supabase initialization are ready. Account/team
  queries may still be loading after reveal.
- On slower startup, the opening wordmark is replaced by the logo-only loader
  as actual initialization continues. There is no additional timed delay.
- All users get the same opening on a new Flutter launch or web reload, not on
  ordinary navigation. Native OS launch-screen assets are unchanged.
- Full-page CueMapLoading now displays only the original animated logo, with
  a nonvisual accessibility label. Inline activity and progress indicators
  remain available for operations that are not full-page loading.
- Reduced-motion preference skips the timed hold and opening/reveal animation and shows a
  static logo instead of a continuously rotating loader.

No backend, database, permission, deployment workflow or icon changes.

## Install and check
From the project root, ensure no conflicting local edits to lib/main.dart,
lib/cuemap_brand_widgets.dart or the loading test. Extract the update. Review
the diff, then run:

    flutter pub get
    flutter analyze --no-fatal-infos --no-fatal-warnings
    flutter test test/cuemap_loading_test.dart test/cuemap_opening_test.dart test/cuemap_launch_transition_test.dart
    flutter test
    flutter run -d linux

Check app launch, reload, slow network, login, team picker, normal navigation,
light/dark mode, and reduced motion. Flutter is not installed in the packaging
workspace, so static inspection and archive validation were performed but
the analyzer/widget tests have not been executed.

The MP4 is an illustrative motion preview of the existing team picker layout,
not a recording of a running Flutter build. No release or deployment has been
triggered.
