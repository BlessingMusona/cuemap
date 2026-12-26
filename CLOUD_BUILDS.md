# CueMap Pro — Cloud test builds

This update includes the Team Portals and Adaptive Workspace source changes plus
`.github/workflows/build-apps.yml`. It is incremental relative to the Studio
Finish release; apply it to your existing Flutter project. It does not overwrite
your generated Android runner or your existing web deployment workflow.

## Save local disk space

The Flaqo OS `build` and Student Hub `src-tauri/target` directories reported in
your terminal are generated build outputs (~5.5 GB combined). If those builds
are stopped and you no longer need their locally compiled binaries, delete only
those outputs. Existing installed apps and source code are not removed, but
future local builds will have to regenerate them.

```bash
rm -rf "$HOME/Desktop/Development/flaqo_os/build"
rm -rf "$HOME/Desktop/Flaqo-New/Flaqo-Student-Hub-Web/src-tauri/target"
df -h /
```

If you need extra storage and all Gradle builds/daemons are stopped, you can
optionally delete `~/.gradle/caches` (4.4 GB in your report). Future local Gradle
builds will download dependencies again. Do not delete the Android SDK, signing
keys, source repositories, backups, or user data. Keep the 14 GB free SharedData
partition for downloaded artifacts.

## Install the patch, review, and push development

```bash
cd ~/Desktop/Development/cuemap
git status -sb
unzip -o ~/Downloads/CueMap-Pro-Cloud-Builds.zip -d .
git diff --check
```

This package includes the team chooser, active team header, launch animation,
responsive mobile UI, and cloud workflows. If you have custom edits in the same
files, back them up or commit them BEFORE extracting.

The first cloud build is triggered by a push to development. Stage the intended
app work and generated Android source (respecting Git ignore rules). The command
below deliberately excludes the stray untracked file `section_id,`.

```bash
git add -- lib test assets android ios linux macos windows web tools sql supabase .github/workflows pubspec.yaml pubspec.lock analysis_options.yaml README.md *.md
git diff --cached --check
git diff --cached --stat
git diff --cached --name-only
```

Review the complete staged file list. Do not stage local.properties,
key.properties, .env files, JKS/keystore files, private signing credentials,
developer secrets, or generated build directories. The app uses its existing
public Supabase configuration; never embed a service-role key in this client.

When the staged changes are correct:

```bash
git commit -m "Release CueMap Pro team portals and add cloud test builds"
git push origin development
gh run list --branch development --workflow build-apps.yml --limit 5
gh run watch
```

Choose the latest **Build CueMap Pro** run. Android, Linux, Windows and the
web-analysis/test job run independently. A failed platform need not block
artifacts from other successful jobs. A push does NOT publish the website or
create a public store release. GitHub Actions usage is subject to your account
and repository plan/quotas; no cloud run is created by this ZIP alone.

## Download only the APK to SharedData

```bash
df -h "/media/$USER/SharedData"
mkdir -p "/media/$USER/SharedData/CueMap-Pro"
gh run list --branch development --workflow build-apps.yml --limit 5
```

Replace RUN_ID with the successful cloud run ID (Android job may succeed even
if another job fails):

```bash
gh run download RUN_ID --name CueMap-Pro-Android-ARM64-Test --dir "/media/$USER/SharedData/CueMap-Pro/android"
adb devices
adb install -r "/media/$USER/SharedData/CueMap-Pro/android/CueMap-Pro-Android-arm64-debug.apk"
```

The CI APK has a temporary runner debug signing key. If a later installation
reports a signature mismatch, STOP rather than uninstalling your existing app:
uninstalling may delete device-only roadmaps/settings. A stable signing key
will be configured separately for updates and public release. The APK is for
ARM64 test devices, not a signed store release or an iPhone binary.

## Other artifacts

- CueMap-Pro-Linux-x64: full Linux portable bundle compressed as tar.gz.
  Extract into a new directory; run its `./cuemap` executable. Keep the
  accompanying data/lib folders. Built on Ubuntu 24.04.
- CueMap-Pro-Windows-x64: ZIP of executable and required DLL/data folders.
  Extract the complete ZIP, then open cuemap.exe. This is not a Windows installer.
- CueMap-Pro-Web-Preview: a web build artifact after analysis/tests pass,
  configured for /cuemap/. This is not a hosted URL.
- Once this workflow exists in the default branch, use the manual workflow
  dispatch options to build an individual platform if desired.

## Publish the website once tests pass

The existing .github/workflows/deploy.yml continues to deploy on main. Review a
pull request from development to main, then merge after platform tests pass.
Check the Deploy CueMap workflow and its exact commit. The public link remains
https://blessingmusona.github.io/cuemap/. Use that web app from Safari on your
iPhone (Share > Add to Home Screen) and from your Android tablet.

No package in this update modifies the Supabase schema or grants new privileges.
Native signed iOS, Windows installer, Linux package/store distribution, and
public Android signing will be separate release steps.

## Validation status

The workflow YAML, packaging and archive contents were checked locally. The
assistant does not have Flutter/Android/Windows runners here; actual CI execution
and device testing are pending. The Flutter SDK version matches the existing
repo's web build (3.50.1). The Android runner was generated by your local
Flutter SDK; its Gradle/SDK compatibility still needs validation by CI.
