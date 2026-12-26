# CueMap — Phase 15: Service planning

Incremental Flutter/Supabase update built on Phase 14B and Phase 13 NoTempo.
No new dependencies, paid accounts, deployment changes or credentials.

## Install
1. In the existing CueMap Supabase SQL Editor, run the Phase 14 and Phase 14B
   migrations included here only if they have not been installed. Then run
   the whole file `sql/cuemap_phase15.sql`. The migration is transactional,
   additive, and finishes with three new RLS-enabled tables. Stop if any
   errors appear. Do not reset the database.
2. Optionally run `sql/verify_phase15.sql` to inspect grants and RLS.
3. Back up the Flutter project's library sources and extract this ZIP into
   the existing project on the development branch.
4. Run:
   ```bash
   flutter analyze lib
   flutter test test/schedule_data_test.dart
   flutter run -d linux
   ```
   Verify before pushing or deploying.

## Where to look

- Services > Team scheduling > Upcoming / Calendar / My invitations /
  Availability / Inbox / Templates / History.
- Services > Scheduling inbox goes directly to the team's inbox.
- Saved service > Team schedule: Service readiness, Add required role,
  Repeat weekly, Save template. The existing setlist and roadmap
  editor remain unchanged from Phase 14B.

### Readiness
An admin or owner sets the number needed for each role, from 1–30 (0 removes
the requirement). Role names must match the assignment roles. The summary
counts approved team members with an accepted or admin-confirmed assignment.
Pending and declined assignments do not fill positions. More musicians than
required do not inflate the readiness percentage. No role requirements =
no readiness percentage. Readiness is not verified attendance.

### Recurring services
Create 1–12 dated weekly services in one transaction. Choose the first date
and whether to copy approved musicians from nondeclined assignments. The source
service is not changed. Songs (including repeated entries) and required role
counts are copied; unavailable musicians for a given new date are skipped.
Deleted song references are omitted. Pending invitations are the default;
optionally confirm all copied assignments explicitly as admin. The
individual musician can still accept or decline. Personal responses, notes,
availability and rehearsals are not copied. Same-day/tentative warnings are
advisory (the app has service dates, not times).
Existing same-name/date services reject the entire batch; this check
serializes this planning RPC per team, not unrelated legacy editor writes.

### Templates
Save a snapshot of the service's name, song order and required positions.
Open Templates to create a new service on a selected date. Templates do not
copy people or responses. They survive deletion or changes to the original
service, and deleted song references are omitted when creating a plan.
Removing a template does not remove previously created services.

### Inbox and calendar
The calendar combines team services, rehearsals and personal assignment
counts. Select a date and tap an event to open the corresponding service
schedule. The dedicated inbox shows the 100 latest records, with a count of
unread records in that view and Mark all read. New invitations, admin
confirmations, assignment removal, service name/date/setlist changes and
rehearsal changes generate database-backed in-app alerts. Immediate admin
confirmation replaces the initial pending invitation alert rather than
duplicating it. The reminder list is calculated on page load for today
through three days ahead, including rehearsals for assigned services. Notifications are fetched on opening/refreshing
the screen; no email, background device push or system alarms.
Only the recipient can read/mark their notifications; even team admins do not
see other members' inbox content. Old alerts may reference deleted services
(no link displayed). No retroactive event notifications for old assignments.

## Test checklist

Use an approved admin, a viewer/editor, and an unrelated-team test account.

1. Create a service with Piano (1), Vocals (2), Drums (1). Invite musicians;
   see readiness update with acceptance or administrator confirmation and
   revert when someone declines. Confirming is still distinct from acceptance.
2. Make a template, change/delete the original service, then create a
   fresh service from the template. Inspect song ordering and requirements.
3. Repeat a saved service three weeks. Verify each date is separate, copies
   the requirements and song order, and starts with new pending invitations.
   Try confirmation mode; ensure musician response is still allowed.
   Mark a musician unavailable on one target date: that date must skip
   their role. Attempt a batch containing an existing name/date; verify no
   partial series was created.
4. Member: check inbox after invite, confirm, remove, move service date,
   edit its songs, and add/change/remove rehearsal. Mark all read and
   refresh. Verify no notifications from other users or teams are visible.
5. In the calendar check month transitions, today's date, selected day,
   event detail navigation and mobile/tablet/desktop layout.
6. Viewer/editor: read readiness and calendar; try direct RPCs for creating
   requirements/templates/recurrences. They must fail; the admin/owner must
   be able to use them. Try cross-team direct IDs, unapproved and anonymous
   sessions. Confirm the private planner helper is not callable by clients.
7. Recheck original Phase 14B confirmation, existing song roadmap editing,
   PDF export, and Phase 13 NoTempo live workspace.

Preparation checks only: Dart delimiter/source inspection, SQL authorization
and grant review, and ZIP integrity. The preparation environment does not
have Flutter/Dart/PostgreSQL; no actual Dart tests, live database migration,
device layout tests or role integration checks have been executed here.
No production deployment or database changes have been made.
