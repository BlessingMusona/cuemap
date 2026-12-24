# CueMap Phase 16 — Service Flow and Run Sheet

This is an incremental update for the existing Phase 15B CompileFix project.
It replaces only setlists.dart and adds three service-flow source files,
a focused test and an additive Supabase migration. The corrected personal
navigation, song editor, scheduling and NoTempo worship view stay installed.

## Install
1. In your existing CueMap Supabase SQL Editor, run the complete
   `sql/cuemap_phase16.sql` file. Phase 15 must already be installed.
   The final result should show cuemap_service_flow with RLS enabled.
   Stop and share the error if any SQL statement fails.
2. Optionally run `sql/verify_phase16.sql` to inspect RLS and grants.
3. Stop the old Flutter process. Back up the Flutter project lib directory,
   extract the update ZIP into the project on your development branch.
4. Run:
   ```bash
   flutter analyze lib
   flutter test test/service_flow_test.dart
   flutter run -d linux
   ```

## Where to find it
Open a **saved service** from the main dashboard or Services tab, then choose
**Service flow & run sheet** in Service details.
Save any pending changes in the existing setlist editor before opening flow.

## Features
- The initial flow contains every song occurrence in its existing saved
  order. Add welcome, prayer, scripture, message, announcement, offering,
  communion, transition or a custom Other moment.
- Tap a row to edit its lead/responsible person (free text), shared cues,
  title (other moments), or estimated duration in whole minutes. The title
  of a song comes from the team song library. A non-song moment can be
  removed in its edit dialog.
- Drag or use the up/down buttons to change the sequence of any moment.
  Reordering songs reorders the canonical service song IDs when saved; the
  parent setlist reloads when you return. Repeated song occurrences remain
  separate. Add/remove songs in the existing setlist, not in the flow.
- Set a starting time or leave it blank. Untimed moments do not pretend to
  have zero duration: clock estimates stop after the first unknown duration.
  Zero minutes is supported for instantaneous cues. Times are team-local
  wall-clock estimates, not device alarms or tempo/BPM.
- **Copy previous flow** loads the shared moments and timing from another
  saved team service into a draft. It preserves the current service song
  order, keeps matching song-occurrence metadata, and omits old songs no
  longer in this service. Review and Save. Existing Phase 15 templates and
  recurring service creation still copy their original song/role structure;
  use this action to reuse the custom run sheet in each newly created service.
- **Run flow** opens a dark, read-only navigation view showing the current
  service moment, its shared lead/cue and what's next. It is local to that
  session, not a synchronized control for all devices. Existing detailed
  Live worship mode remains separate and unchanged.
- **Export run sheet** creates a separate multipage PDF. The existing
  service packet of musical roadmaps is unchanged. Unsaved, uninitialized
  or reconciled flows are labeled DRAFT in run-sheet PDF/preview.
- **Copy flow** copies shared flow details to clipboard, including unsaved
  text, so the user can retain work after a revision conflict.
- If the setlist was separately changed, song occurrences are matched by
  song ID in order and replaced in the existing song slots. Matched song cues
  and durations travel with their song; non-song moments retain slot order.
  Added songs appear at the end if no song slots remain. Removed song
  occurrences are omitted. An editor is prompted to review and save.

## Access & data
Approved viewers can view, run and export; approved editors and team
admins/owner can save. The new table is read-only directly from the client.
The save RPC derives the team from the service, checks edit permission, locks
the service, compares both revision tokens, validates each item and preserves
the exact multiset of song occurrences. If order changes, the song order and
flow write are part of one transaction. Flow-only saves produce a Phase 15
in-app service change notification for assigned members; song order changes
use the existing service-edit notification trigger. No personal notes are
read or written. No other existing permissions/migrations are replaced.
Max 150 items per flow; duration 0–360 minutes, shared instruction max 300
characters, title max 120 and lead max 80. Deleting a parent service removes
its saved flow. No new accounts, services or dependencies required.

## Test checklist
Use an approved admin/editor, viewer and unrelated team account.

1. Create a saved service containing a repeated song. Open flow, add a prayer,
   scripture, transition and message. Edit titles, lead, shared cues and
   durations. Set start time and confirm estimated start values are
   sensible; leave one untimed and verify subsequent start times disappear.
2. Drag a song earlier and save. Return to service plan; verify canonical
   song order matches and repeat occurrences are kept. Reopen flow and verify
   same moments, cues and timing. Save a flow with no songs.
3. Change the existing setlist separately (add/remove/reorder songs), reopen
   flow, verify preserved non-song moments and matched song notes. Save and
   verify after reopening.
4. Copy a previous flow onto another saved service with a different song
   order; verify destination order remains unchanged, source is unchanged,
   and copied moments save correctly.
5. Export a run sheet, verify it's readable and excludes private notes.
   Run previous/next in the live flow view. Ensure original song packet,
   Live worship mode and account navigation are still usable.
6. Use two sessions: after A saves, B's stale flow save must fail without
   changing song order or overwriting the newer flow. Try differing song
   counts via RPC: reject. Copy draft if save conflicts. Viewer cannot save
   via UI or RPC. Test another team's service ID and anonymous/unapproved
   accounts; verify rejection. Verify notifications reach assigned members.
7. Test narrow-screen and desktop layout, Back confirmation with unsaved
   changes, and Phase 15B main dashboard navigation.
8. Keep the changes on development until Flutter compilation, PDF generation
   and Supabase role checks pass.

Static Dart delimiter checks, SQL scope/permission checks, original setlist
preservation checks and ZIP integrity were performed. Flutter, Dart and
PostgreSQL are not available in the preparation environment, so the included
unit tests, PDF generation, DB migration, live permission tests, device
layouts and UI interactions have not actually been executed. No live backend
or production deployment was changed.
