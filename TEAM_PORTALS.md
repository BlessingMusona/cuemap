# CueMap Pro — Team portals and opening sequence

This is an incremental/cumulative UI update for the Studio Finish and Adaptive
Workspace versions. Install into your existing CueMap Flutter repository.
No new Supabase migration is required. The existing approved-account gate,
`create_team` RPC, team memberships, row-level security policies, and
deployed team-account Edge Function remain in use.

## New workflow

1. Sign in with your CueMap Pro account.
2. Select one of the team portals the server allows you to access. An account
   with multiple memberships gets a separate entry for each team. The platform
   owner retains their existing authorized owner access.
3. Create a team using **Create team**. The existing RPC creates the team and
   administrator membership; after reloading the authorized directory the app
   enters the new portal if it can identify the new team unambiguously.
4. Use **Switch team** in the persistent team header to return to the directory
   without signing out. The old portal navigator and team page state are
   disposed; existing route leave guards are respected.
5. Inside the portal, Home, Services, Songs, People and Live worship use the
   selected team ID. Personal roadmaps, account settings, Share, About and
   Owner Studio remain account-level tools. No standalone team database is
   created, and no public team directory or new privilege is introduced.
6. The new opening sequence is about 1.25 seconds per app launch/reload:
   the C makes a full orbit, the five waveform bars bounce, and the CueMap Pro
   wordmark appears. With reduced-motion enabled the startup animation is
   skipped. Slow network startup still uses the prior loading animation.

## Local installation

Stop the running Flutter instance and review/save any local edits first.

```bash
cd ~/Desktop/Development/cuemap
git status -sb
unzip -o ~/Downloads/CueMap-Pro-Cloud-Builds.zip -d .
git diff --check
flutter pub get
flutter analyze
flutter test
flutter run -d linux
```

## Publish the latest web app

The existing `.github/workflows/deploy.yml` deploys GitHub Pages on a push to
`main` (and also supports manual workflow dispatch). Extracting a ZIP on
your computer or pushing to `development` alone will not update the public URL.

After tests pass, check which files are changed, review the changes for
secrets and unrelated files, and commit the CueMap development work. For
example, if you are on `development` and the listed paths are intended changes:

```bash
git status --short
git diff --check
git add lib test assets web tools ios linux macos windows sql supabase .github/workflows pubspec.yaml pubspec.lock TEAM_PORTALS.md MOBILE_WORKSPACE.md
git diff --cached --check
git diff --cached --stat
git commit -m "Add CueMap Pro team portals and opening animation"
git push origin development
gh pr create --base main --head development --title "Release CueMap Pro" --body "Publish the tested CueMap Pro workspace, adaptive layouts, and team portals."
```

Review the pull request and merge only when ready. If one already exists,
use it instead of creating a duplicate. When the deployment starts:

```bash
gh run list --workflow deploy.yml --branch main --limit 5
gh run watch
```

Choose the new Deploy CueMap run and wait for success. Use
https://blessingmusona.github.io/cuemap/ on all devices. Try an incognito/private
window to distinguish an older cached web app from an older deployed release,
then refresh the regular page. Avoid erasing site data, which could delete
device-local personal roadmaps. If it still shows the old app, inspect the
successful run's branch and commit and confirm GitHub Pages uses GitHub Actions.

## Test checklist

- Sign in with an approved account having two teams. Both should appear.
- Choose Team A; verify its services, songs, members, and calendars are separate
  from Team B. Switch teams, verify only Team B contents appear.
- Create a new team and confirm administrator controls and fresh empty planner.
- Sign in as a member without a team: create team option and personal library
  should be available. No unrelated teams appear.
- Remove a test account's membership: after reloading its directory, the old
  portal should not be selectable. Server RLS remains the ultimate authority.
- Confirm a guarded editor or pending dialog cannot be bypassed by switching.
- Test startup animation after app restart and web refresh, and reduced motion.
- Test iPhone Safari and Samsung tablet in portrait and landscape; see
  MOBILE_WORKSPACE.md for Android setup and native build guidance.

Flutter/Dart are not installed in the packaging environment. The ZIP was
validated and regression tests are included; actual execution remains to be
verified on the user's Flutter environment. No GitHub push or deployment was
performed by the packaging assistant.
