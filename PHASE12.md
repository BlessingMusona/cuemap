# CueMap — Phase 12: Service planner

This incremental source update replaces `lib/setlists.dart` and adds
`lib/service_plan.dart`, `lib/service_packet.dart` and two targeted tests.
It is compatible with Phase 10 Stable and Phase 11/11B. Install on the
development branch first; it does not replace the Phase 11 arrangement editor,
authentication, dashboard, team permissions, or existing live-mode code.

## What's included

- Search services by name or ISO date. Upcoming is the default and includes
  today; past services are sorted newest first. All includes any legacy rows
  with an invalid date.
- List and month-calendar views, month navigation, selectable dates, per-day
  service markers, and date-aware service creation.
- Responsive service detail workspace: desktop side-by-side service details
  and setlist, compact scrolling layout on phones and smaller windows.
- Service title/date, song count, unique-song count, keys, and unavailable-song
  feedback. No estimated durations are fabricated.
- Searchable, multi-select team song picker. Selecting songs adds them in the
  order clicked. Reopen the picker to add another occurrence of the same song.
- Drag to reorder; remove one occurrence without deleting the library song.
- Tap a song to open its latest shared roadmap in view-only mode and use the
  existing personal-note workflow. Edit the shared roadmap in the team song
  library as before.
- Duplicate a saved service into an unsaved next-week plan with independently
  editable title, date and order. The original service remains untouched.
- Save without leaving, with the existing revision check and updated returned
  ID and revision after each successful save. Failed saves keep the draft
  open; Copy song order provides readable recovery text. Back offers save,
  discard or keep editing when changes are unsaved.
- Copy song order, export a PDF service packet containing a cover/order page
  and each shared roadmap, or enter the existing Live worship mode. Export
  and live preview use current team-library cues; draft actions are labeled
  separately. The PDF contains no personal notes. The existing single-song
  PDF export is unchanged.
- Ctrl/Cmd+S saves the team service when the editor shortcut has focus.

## Data and permission compatibility

The update writes only the existing `setlists` fields: `name`,
`service_date`, `song_ids`, and `team_id` on insert. Existing row-level
security and revision checks remain in place. No SQL migration or new account,
service, package, or paid dependency is necessary. View-only users cannot
create, edit, duplicate, save, reorder or remove shared setlist entries through
the planner. Shared personal notes remain in their separate existing flow.

Service plans in this release are **song-only** and date-based. Non-song items
(prayers, announcements, scripture, transitions), service start times and
member-by-service scheduling would need further schema work; they are not
simulated or hidden in song data. Draft changes are in memory and can be lost
if the browser is refreshed, the process crashes, or the app is force closed.
Revision conflicts require reopening the current version rather than forcing
an overwrite.

## Install and test

From the CueMap project directory, first confirm you're on the development
branch and back up the current lib folder. Extract the ZIP into the project.

```bash
flutter analyze lib test/service_plan_test.dart test/service_packet_test.dart
flutter test test/service_plan_test.dart test/service_packet_test.dart
flutter run -d linux
```

Run these new tests explicitly; the old starter widget test may still reference
an obsolete MyApp class.

## Acceptance checks

1. Open any team service from the existing dashboard, confirming it opens the
   exact service and not the service list. Open Services and switch list /
   calendar, change months, select a day, and search.
2. Create a service from a calendar day. Set title and date. Multi-select
   songs, add a repeated song, reorder, remove one occurrence. Save twice and
   confirm only one service record is created.
3. Reopen the saved service; confirm title, date and order. Tap a song and
   open its personal notes without changing the shared roadmap.
4. Duplicate a saved service. Confirm the suggested date is one week later,
   then modify and save the copy. Verify that the original was not changed.
5. Export a packet and inspect the cover and song pages, including repeated
   songs, cue boxes, abbreviations and bars. Confirm no personal notes appear.
6. Test two editor sessions: save the first, then attempt a stale save from
   the second. Confirm the save is rejected and Copy order preserves the draft.
7. Try to leave an unsaved service; test Keep editing, Discard, and Save and
   leave. Verify expected changes persist.
8. Sign in as a viewer. Confirm no editing controls, but PDF, roadmap view,
   personal notes and live mode remain available.
9. Check normal and maximized desktop, narrow mobile and dark mode.

Preparation validation: ZIP structure, source delimiter/interpolation checks,
existing schema and entry-point checks, and unchanged live-mode source.
The environment does not have Flutter/Dart installed; tests, PDF rendering,
real Supabase operations and visual/device testing have not been executed.
