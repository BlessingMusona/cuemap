# CueMap — Phase 14B: Confirm assignments without waiting

This archive includes Phase 14 and the confirmation update. It is an
incremental update for the existing CueMap project, not an independent app.
Keep your existing account, team, service, roadmap and personal note data.

## Install in this order

1. Run the original migration in `sql/cuemap_phase14.sql` only if Phase 14
   scheduling has not yet been installed.
2. Run the entire new `sql/cuemap_phase14_confirm.sql` in your existing
   CueMap Supabase project's SQL Editor. If you already installed Phase 14,
   this is the only SQL you need. Stop if an error is returned.
   Expected result: anonymous_confirm=false, authenticated_confirm=true,
   anonymous_create_confirm=false, authenticated_create_confirm=true,
   direct_assignment_update=false.
3. Back up the app's lib folder, then extract this ZIP into the same Flutter
   project on the development branch. The old Phase 14 files in the ZIP are
   retained unchanged except for the three scheduling source files and tests.
   No new dependency or paid account is needed.
4. Run:
   ```bash
   flutter analyze lib
   flutter test test/schedule_data_test.dart
   flutter run -d linux
   ```

## Usage

Open a service > Team schedule > Assigned roles.

- **New invitation**: select a member and role, turn on **Confirm assignment
  now**, and click **Confirm assignment**. This creates a confirmed assignment
  atomically without waiting.
- **Existing pending invitation**: click **Confirm assignment** on the member's
  role card and approve the confirmation dialog.
- Turn the switch off to send a normal invitation instead.
- A confirmation is visibly labeled **Confirmed by admin**, not Accepted.
  Once confirmed, the assignment no longer counts as pending; separate
  accepted, admin-confirmed, pending and declined counts appear in schedule
  summaries. The musician can still accept or decline; that personal response
  takes precedence. Admin confirmation does not overwrite a previous personal
  response. The database preserves the confirming user's ID and timestamp.
- Confirmation uses server-enforced administrator/owner permission and requires
  an approved member. Editors and viewers cannot confirm for another person.
  No direct assignment update grant is added.

## Test with two approved test accounts

1. As team admin, confirm a new assignment. Refresh; it should appear once,
   with a Confirmed by admin label and correct summary counts.
2. Create a normal invitation. Confirm the existing pending invitation.
   Refresh and check it moves from Pending to Admin confirmed.
3. As the assigned member, check My invitations: the label is visible and
   Accept/Decline still work. Try Decline and ensure the admin's status becomes
   Declined. Ensure a previously accepted or declined assignment has no admin
   confirmation button. 
4. Verify as editor and viewer that there is no confirmation button and
   that direct confirmation RPC calls are rejected; verify other-team and
   unapproved accounts cannot confirm an assignment.
5. With a pending invitation open in two sessions, have the member respond
   before the admin confirms; the stale admin action must fail without
   overwriting their response.
6. Check normal scheduling and previous roadmap/PDF/no-tempo features.

No Flutter SDK or PostgreSQL server was available in the preparation
environment. The included Dart tests and live SQL migration have not been
executed. Run them in your development environment before deploying.
