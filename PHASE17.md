# CueMap Phase 17 — Connected Live Worship

Incremental update for the installed Phase 16 application. No new dependencies,
accounts or paid services are required to install it. It uses the existing
Supabase project's database and Realtime, subject to that project's quotas.

## Install

1. In your existing CueMap Supabase project, apply the entire
   `sql/cuemap_phase17.sql` in the SQL Editor. Stop if any SQL statement fails.
   The transaction preserves previous tables and settings. Optionally run
   `sql/verify_phase17.sql` (both new tables must have RLS enabled and
   authenticated clients should have SELECT but no direct write grants).
2. Stop the old Flutter process and back up the existing lib directory.
   Extract the ZIP into the Flutter project on the development branch.
3. Run:
   ```bash
   flutter analyze lib
   flutter test test/live_sync_test.dart
   flutter run -d linux
   ```
   If installed, also run the earlier live-session and live-worship tests.

## Use

- Open a saved service in the dashboard or Services tab. In Service details,
  select **Connected live session**. The old local live mode is still available
  as **Independent live mode**; an unsaved service can still be previewed.
- A team admin, Owner, or approved member assigned Worship leader / Music
  director with accepted or admin-confirmed status can start the service.
  Select **Start live session**, then **Enter leader controls**.
- Team members open that same service and **Join and follow**. If they opened
  the lobby before the service started, tap Refresh.
- When the leader selects a song or cue, following devices see the position
  move. The leader waits for a server acknowledgment before advancing again.
- A musician can tap **Go independent** (or navigate manually) then **Follow
  leader** to jump back to the last confirmed position. Rehearsal always
  switches to independent mode. Each device keeps its own text size, focus
  setting, abbreviation labels and personal notes.
- On a detected connection failure, the loaded snapshot remains navigable
  locally. Retrying/automatic polling can reconnect, but will not switch the
  musician back to Follow or the leader back to broadcasting automatically.
  Select **Follow leader** or **Resume broadcast** explicitly. The first
  reconnect jumps to the last confirmed shared position, not any local changes.
- Returning to the lobby does not end the session. The active controller can
  end it explicitly. Another eligible leader can refresh, confirm **Take live
  control**, and then enter leader controls or end the session. The old leader
  falls back to independent mode when the transfer is observed.
- Ended/replaced sessions can be navigated locally while the screen is open.
  Return to the lobby and refresh to join a new session.

## Data and boundaries

Only one active connected session per saved service. Each start freezes the
server's saved song order and shared roadmap cues (including repeated songs
and placeholders for unavailable songs), max 200 song occurrences / 2 MB.
No tempo/BPM, private notes, account secrets or full roadmap metadata are
copied to the shared snapshot. Personal notes are fetched with the original
signed-in-user and roadmap filters. No change to personal-note permissions.
Service-flow non-song moments and the Phase 16 run sheet/PDF remain separate
and unchanged; this upgrade synchronizes musical roadmap cues, not the
separate flow runner.

The small cursor row contains the controller user ID, active flag, session ID,
song and cue indices, revision and update date. All cursor updates use
server-authorized RPCs with a locked row and exact session/revision checks.
Viewers cannot write the cursor unless they qualify as the assigned service
leader. Direct writes to both new tables are revoked. The snapshot persists
until the next start or deletion of the service; only approved team access can
read it. Realtime is enabled for the cursor table only; the app uses events to
trigger an RLS-checked read, plus a five-second polling fallback. Connectivity
is based on successful reads/writes, not a presence or heartbeat guarantee.
A detected account/access loss clears the live screen (as with the old sign-out
handling). An offline copy already in memory cannot be remotely erased until
the app detects access loss.

No queued offline writes or background notifications. No changes to
navigation shell, account gate, song library, PDF exports, scheduling,
settings, or deployment files. This is a development update, not a published
release. SQL must be applied before the new connected feature works.

## Test checklist (two devices/accounts recommended)

- Apply the SQL successfully and inspect grants, RLS and Realtime publication.
- Start a saved service containing at least two songs, including a repeated
  song and an empty sequence. On a second account with viewer access, join
  the same service. Check exact song/cue highlighting and repeated occurrence.
- Verify manual viewer navigation does not move the leader; follow again
  and verify immediate alignment. Rehearsal never broadcasts.
- Verify different personal notes on two accounts and no private notes in
  cuemap_live_snapshots. Verify unrelated team members cannot see the rows.
- A viewer without the accepted/confirmed assigned leadership role cannot
  start, take control, end, or write the shared cursor. Verify pending and
  declined assignment holders cannot lead. Test authorized assigned leader.
- A second eligible leader takes over; the former leader loses broadcast
  access. Try ending from the new controller; verify followers see session end.
- Disconnect a follower and then a leader; wait for detection. Verify local
  navigation remains available and reconnecting does not broadcast local moves.
  Then explicitly follow/resume. If a write times out, its commit status may be
  unknown until the next successful read; no automatic replay is performed.
- Start another session; old live screens must not control or follow it.
- Verify service flow, independent live mode, dashboard navigation, roadmap
  edit and PDF export still work.

Source delimiter / archive checks were performed during packaging. Flutter
analyze/tests and the SQL migration require your installed SDK and Supabase
project; they were not executed in the packaging environment.
