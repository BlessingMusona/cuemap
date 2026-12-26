# CueMap Pro — Phase 20

Cumulative upgrade for Phase 18 or Phase 19. This archive replaces the Phase 19
visual direction rather than requiring it to be installed first.

## Layout
- Compact desktop icon rail: Home, Services, Songs, Teams, Live, Personal, More.
  Phones and smaller tablets retain the five-destination bottom navigation;
  More contains Live, Personal, Share and About.
- Home is organized around one next-service panel and two focused sections,
  Service agenda and My workspace. No duplicate statistic tiles.
- Service creation is offered to users with edit access; calendar opens directly.
  Service-specific schedule and flow open from the next-service panel.
- Service plans maintain desktop split editing and now offer Details/Setlist
  tabs on small screens. Existing PDF, scheduling and live/stage logic remains.
- Pro charcoal/amber with light and dark themes. The existing app identifier,
  authentication and personal data storage are unchanged.
- Teams contains a separate Team management section for admins and owner.
  Manage access from the selected team's People page. Add an approved existing
  account, edit roles/instruments, remove members, or create a new account.
- All approved users can open Share CueMap and About from More; share also has
  a header shortcut. Share copies the public link or a prepared message for use
  in any messaging app. It does not grant team membership.
- About names Blessing Musona as developer and Flaqo Studios as publisher, with copyright credited to both.
  The default link matches the existing GitHub Pages workflow and repository
  path; verify it before publishing. Override via
  `--dart-define=CUEMAP_PUBLIC_URL=https://your-public-url/`.
  Version defaults to the current pubspec version 1.0.0; update the define
  CUEMAP_VERSION on future releases if the version changes.

## 1. Backend setup (required for Create account only)

Run **sql/cuemap_phase20.sql** in the existing CueMap project's Supabase SQL
Editor. Then run **sql/verify_phase20.sql**. Expected privilege result:
service_role = true, authenticated = false, anon = false. Check that the
existing auth.users profile-registration trigger is enabled.

Deploy **supabase/functions/create-team-account/index.ts** as the
`create-team-account` Edge Function in the same project. The hosted runtime
provides SUPABASE_URL, SUPABASE_ANON_KEY and SUPABASE_SERVICE_ROLE_KEY. Keep
JWT verification enabled. Do not paste secret keys into Dart, any client,
Git, or the chat. The function independently validates the user session and
checks team access before using its privileged Auth Admin API client.

If the Supabase CLI is installed and authenticated, from the project root:
```bash
# Only if supabase/config.toml does not exist:
supabase init
supabase functions deploy create-team-account --project-ref cxpeyahdupwucgepgqvs
```
Alternatively create the same named Edge Function in the project's dashboard
using the supplied index.ts and deploy with JWT verification enabled.

The server generates an initial password and returns it only after successful
team membership and approval. Global auto-approval behavior for normal
registrations is not altered. The administrator should privately send the
initial credentials to the new member, who should change the password after
signing in via Account settings. A forced first-login password change is not
implemented. Existing usernames are never reused or modified by provisioning;
use Add existing member instead.

If Auth user creation succeeds but membership finalization fails, the function
attempts to delete only that newly created Auth user. A failed cleanup may leave
a reserved username. If that occurs the platform owner should inspect the
Authentication user and audit records before removing any account. No
credentials are returned on a failed finalization. Do not change the existing
registration trigger or relax RLS to make this feature work.

## 2. Local verification

```bash
git diff --check
flutter pub get
flutter analyze lib
flutter test
flutter run -d linux
```

Optional offline backend tests (Node 24+, no network or secrets):
```bash
node --test test/backend/create_team_account.test.mjs
```

Eight mocked edge handler cases passed in the preparation environment.
The live Supabase database, Edge deployment, Deno type-check and Flutter
runtime were not available there. Do not publish until real integration
tests pass.

## 3. Real-account smoke tests

Use disposable test accounts/teams, not an existing member's username:
1. Owner/admin: open Teams > Team management > Create account. Choose Viewer,
   verify the account shows in the selected team and signs in without approval
   waiting even with normal automatic approval disabled.
2. Existing username: ensure creation fails and the existing account remains
   unchanged. Try Add existing member from the team management page.
3. Viewer/editor in the team: confirm management actions are not displayed.
   A direct request to the Edge Function as that user must return 403.
4. Admin of Team A: a direct request for Team B without admin access must
   return 403. Regular registration remains subject to the existing approval
   setting. Verify no auto-assignment to other teams or owner elevation.
5. Verify launch, About, link copying, all dashboard actions, phone/tablet
   layouts, personal roadmaps, service plan save, PDFs, connected live view.
