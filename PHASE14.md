# CueMap — Phase 14: Team Scheduling and Musician Invitations

Incremental update for Phase 13 NoTempo. It adds the scheduling feature and
keeps the existing team membership permissions, account system, service
planner, PDF export and no-tempo live workspace.

## Important: install the SQL migration first

1. Open your **existing CueMap Supabase project** and its SQL Editor.
2. Create a new query. Paste the complete contents of
   `sql/cuemap_phase14.sql` and Run. It is transactional and checks that
   the service schema exists and uses UUID service/team IDs before creating
   new tables. If it errors, stop and share the complete error.
3. The final query should show three new tables with RLS enabled. Optionally
   run `sql/verify_phase14.sql` to inspect the policies and direct grants;
   it is read-only.
4. After the migration succeeds, extract this ZIP into the existing Flutter
   project on the development branch, after backing up lib. There are no
   paid services, packages, or new accounts to configure.

Use the same Supabase project as Phase 13. Do not rerun the foundation SQL
or delete/recreate any existing tables.

## What to open

- Services tab > Team scheduling > Choose team
- Team workspace > Scheduling
- Open a saved service > Team schedule
- Team workspace > People > Select a person > Member profile

## Features

- Admins/owner schedule actual approved members for service-specific roles.
  A musician can have multiple roles, each with its own invitation.
- Every invited member can accept or decline their own assignment; editors do
  not automatically gain scheduling-administrator powers.
- The Upcoming screen shows team service invitation counts and rehearsals.
  My invitations lists upcoming personal invitations; History lists past
  responses and past services.
- Availability: available, tentative, unavailable, or clear a selected day.
  Availability is readable by that member and authorized team admins/owner,
  not ordinary teammates. Members may only change their own availability.
- Advisory conflicts warn about tentative/unavailable dates and other
  nondeclined service assignments on the same day within this team.
  Services currently have dates, not times; these warnings are not proof of
  an overlap and do not prevent scheduling.
- Rehearsals: admin-created date, local time, name, location; edit/remove
  controls and revision checks. Time is presented as entered, not converted
  across time zones.
- Member profile shows instrument roles, access labels, upcoming assignments,
  and past invitation history. Existing edit/access controls remain available.
- Services continue to open directly from the dashboard, and song setlists
  do not store or expose personal note content through scheduling.

Invitation delivery is **in-app** via My invitations, not push or email.
History records invitation responses, not verified attendance. Removing a
member or service cascades to its scheduling records using foreign keys.
Scheduling uses the existing team and approval functions. It does not alter
any personal-note policies.

## Permission design

| Operation | Viewer | Editor | Team admin / owner |
|---|---|---|---|
| Read team roster and rehearsals | Yes | Yes | Yes |
| Respond to own invitation | Yes | Yes | Yes |
| Set own availability (must be a member) | Yes | Yes | Yes |
| Read other members' availability | No | No | Yes |
| Invite/remove musicians | No | No | Yes |
| Add/edit/remove rehearsals | No | No | Yes |
| Edit other members' invitation responses | No | No | No |

The new tables have RLS. Invitation creation and response, and availability
writes use scoped database functions. The database derives the service's team
from the service ID. Team membership and service/team matching have foreign
keys. Only rehearsal admin updates have direct column-level grants; direct
invitation edits are not granted. An owner can manage any team under the
existing owner policy but must be an actual team member to set personal
availability or receive an invitation.

## Verification

From the project:

```bash
flutter analyze lib
flutter test test/schedule_data_test.dart
flutter run -d linux
```

Check with at least two APPROVED test accounts (an admin and a viewer/editor)
in a test team:

1. Create and save a test service. Admin: assign the member to Piano and Vocals;
   repeat the same role and verify no duplicates are created.
2. Member: open My invitations; accept one and decline the other. Admin:
   refresh and confirm statuses updated. Member cannot remove or invite other
   people. Try as editor as well.
3. Member: submit Unavailable for a day. Admin: select the same day and see
   the advisory warning when assigning that member; another ordinary member
   must not see this availability. Verify clearing works.
4. Admin: schedule another service on the same date. Verify an advisory
   warning for pending/accepted assignments, but not for declined invitations.
5. Add, edit and remove a rehearsal. Viewer/editor sees it but cannot mutate
   it. In two admin sessions verify stale rehearsal updates are rejected.
6. Select a member card; verify the profile and existing manage-access action.
7. Verify a user from an unrelated team cannot read or mutate scheduling rows
   even when supplying a service/assignment ID directly. Verify suspended
   accounts and anonymous sessions cannot use scheduling RPCs.
8. Test phone/tablet/desktop widths; check previous roadmap editor, service
   PDF export and Phase 13 NoTempo live view still work.
9. Keep tests on development; publish only after verifying the actual role
   and account checks against your Supabase project.

Preparation checks: lexical Dart source checks, ZIP integrity, comparison to
Phase 13 NoTempo live launch, and static SQL scope/grant review. The preparation
environment has neither Flutter/Dart nor PostgreSQL; the Dart tests, database
migration and live permission checks have not been executed. No live database
or production site has been changed by this package.
