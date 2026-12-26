# CueMap Pro — Studio finish

Apply over CueMap-Pro-Navigation-Polish (the working update with the light/dark
collapsible sidebar). The dashboard, launcher icon, app identifier, auth
configuration, database schema, team permissions and existing data are retained.

## What changed

- The scheduling navigation has icon-led tabs. The inbox groups reminders and
  notifications, uses event-specific icons, readable dates, and an explicit
  unread state. Mark all read and service-opening callbacks retain their
  existing behavior, including the repository's most-recent-100 limit.
- Owner Studio account management has colored status indicators. The branded
  account access dialog explains each of the existing four status values,
  selects only a changed value, and retains the separate confirmation before
  the existing review_account RPC. Owner accounts remain protected.
- Other common choice dialogs use icon-led selection cards and the existing
  charcoal/amber header. The desktop rail remains visible but is dimmed with
  full dialog barriers.
- A shared Cue Wave loading widget draws the original logo geometry: the
  charcoal tile and five bars stay fixed while the amber C revolves around
  the center. The mark pops in, and respects the device's reduced-motion
  preference. It appears on actual full-page waits (startup, authentication,
  dashboard/team data, scheduling, library, setlists, notes, service flow,
  and Owner Studio). Existing inline progress for saves and live-stage
  operations remains compact. No artificial delay is added to instant pages.
- The Flutter startup frame is mounted before preferences and Supabase
  initialization finish. Native OS launch screens are unchanged.
- The Pro wordmark uses the logo amber in dark mode and a darker amber for
  contrast on light surfaces.
- Fixed the Future-returning setState refresh callbacks in scheduling and
  team setlists, which can trigger Flutter's synchronous-setState assertion.

## Install and check

Back up local modifications first.

    cd ~/Desktop/Development/cuemap
    unzip -o ~/Downloads/CueMap-Pro-Studio-Finish.zip -d .
    flutter pub get
    flutter analyze lib
    flutter test test/cuemap_loading_test.dart test/account_status_dialog_test.dart test/scheduling_inbox_test.dart test/cue_dialogs_test.dart test/workspace_shell_test.dart test/phase20_ui_test.dart test/workspace_topbar_test.dart
    flutter run -d linux

Open the app from a cold start, then open Scheduling and refresh, and try
the notification inbox. In Owner Studio open a non-owner account, select a
different status and cancel the confirmation to verify no account is changed.
Check the narrower window and dark mode including the sidebar toggle.

The Flutter SDK is not installed in the preparation environment; the source
diff and ZIP were checked but analyzer, tests and visual verification must
be performed on your laptop. No Supabase redeployment is necessary.
