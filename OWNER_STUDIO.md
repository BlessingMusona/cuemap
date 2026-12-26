# CueMap Pro — Owner Studio 2.0

Incremental update for development after the team portals/cloud-build updates.
It includes the existing Songs const fix and obsolete counter-test fix. It does
not replace your platform configurations, application logo, Supabase keys, or
team access policies. Back up/commit local changes before extracting.

## Install

1. From the CueMap project root, extract the update archive.
2. In the existing CueMap Supabase project, open
   https://supabase.com/dashboard/project/cxpeyahdupwucgepgqvs/sql/new
   and run the entire file `sql/cuemap_owner_studio.sql`.
   It creates additional service-only tables and restricted event functions.
3. Deploy the Edge Function:
   `npx supabase functions deploy owner-studio --project-ref cxpeyahdupwucgepgqvs`
   Keep JWT verification enabled; the handler also calls auth.getUser and checks
   the current approved platform-owner profile on every request.
4. Run `flutter pub get`, `flutter analyze --no-fatal-infos --no-fatal-warnings`,
   `flutter test`, and `flutter run -d linux`.
   For the offline backend tests, use Node 24+:
   `node --test test/backend/owner_studio.test.mjs`.
5. Sign in as Blessing (platform owner), then open Owner Studio from the
   team-portal directory or Settings. The Studio is also responsive on other
   platforms. Non-owner accounts, including team admins, cannot use its API.

## Optional GitHub integration

Keep the repository-specific fine-grained PAT out of Flutter, the repository,
and logs. Use the GitHub personal access tokens page to create a token scoped
to BlessingMusona/cuemap with Actions: Read-only for monitoring, or Read and
write if dispatch is required. Add it as `CUEMAP_GITHUB_TOKEN` using the CueMap
project's Edge Function Secrets UI. Configure an expiry and rotate as needed.
GitHub integration is optional. Do not reuse an organization-wide PAT.

Set `CUEMAP_ENABLE_DEPLOYMENTS` to `true` in Supabase Edge Function Secrets
only when ready for deployment writes. With it unset the Studio is read-only
for GitHub Actions. Dispatches always target build-apps.yml on development
(test artifacts) or deploy.yml on main (public GitHub Pages); GitHub requires
manually dispatched workflows to exist on the default branch. Both require
explicit confirmation. The requests never merge branches or release native
apps to stores. Existing GitHub environments and protections still apply.

## What to verify

- Owner can unlock with current account password. Wrong password fails.
- Lock Studio clears data; reopening asks for verification. Settings allow
  disabling the extra gate, or changing the fixed 5/10/30-minute timeout.
  Owner-only authorization remains mandatory; this optional lock is for the
  new Studio API, not the existing team/owner RPCs. One verification token
  per owner; unlocking elsewhere invalidates the previous token.
  Manual lock and exit revoke the token best effort (network failure can
  leave server verification valid until expiry). No credential is stored on
  the device. Already submitted requests may complete after locking.
- A regular member/team admin cannot see the portal or call the Edge Function.
- Overview/account/team counts correspond to the existing database. Account
  approvals continue through existing RPCs. Owner status cannot be changed.
- Copy an app link/invitation from the Share page; refresh the Studio. These
  counts cover successful recorded in-app copy actions only, not delivered
  messages, actual recipients, clicks, historic activity, or external shares.
  Events are rate-limited, recorded only for approved signed-in users, and are
  best-effort (offline copies may not count). About explains the data collected.
- Error Center records rate-limited framework/uncaught runtime categories for
  signed-in approved users. It is not comprehensive crash reporting; caught
  errors, offline errors, fatal startup failures and errors before login may
  not appear. No raw error strings, stacks, song material, notes, credentials
  or copied links/messages are collected. Resolving an incident acknowledges
  it, not fixes it. Data is stored in the existing Supabase project; configure
  retention as usage grows.
- Deployments shows the eight latest runs for each configured workflow,
  jobs/failed step names and artifact details from the latest run per workflow.
  Copy the GitHub run link to inspect full logs or download artifacts.
  No direct artifact download, rollback, progress streaming or iOS signing.
- Security settings and owner actions have a best-effort Studio audit trail,
  not a tamper-proof audit system.

## Validation status

Offline mock-based Edge Function regression tests passed with Node 24.
Flutter SDK and live Supabase/GitHub credentials were not available in the
packaging workspace. Flutter compilation, widget tests, migration execution
and live integration still need to be verified in your existing environment.
No GitHub push, production deploy or database modification was performed.
