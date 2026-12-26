# CueMap Pro — Adaptive workspace

Incremental update for the Studio Finish version. No new Supabase migration or
package dependency. Your existing accounts, permissions, teams, roadmaps, service
plans and live sessions use the same data and backend.

## What changed

- Desktop: quieter surface hierarchy, compact panels, reduced sidebar spacing,
  a slim toolbar and fewer unnecessarily large gaps. The existing amber accent,
  Cue Wave identity, loading animation, professional dialogs and dark theme remain.
- Services → My schedule: pick your team, view your own upcoming invitations and
  assignments, see the real role/date/status, accept or decline pending invitations,
  and open service scheduling. The calendar filters your own assignments.
  Team plan, Calendar, Invitations, Availability, Inbox, Templates (administrators)
  and History are still present in the scrollable tab strip.
- Phone: Home, Services, Songs, Live and More in a bottom navigation bar. Teams,
  personal roadmaps, settings, Share and About remain available. My schedule
  keeps assignments visible first with a collapsible calendar.
- Tablet: portrait stacks panels; wide landscape uses a collapsible navigation
  rail and two-column layouts where there is sufficient content width.
  The existing live worship and synchronization flows are retained.
- Web installation: updated iPhone home-screen icon and web app metadata.
- Android: optional setup script to generate the missing native Android runner
  using your installed Flutter SDK. The proposed package ID is
  `com.cuemap.cuemap`, matching the existing iOS identifier.

## Install on Ubuntu (from your existing repo)

Stop the running Flutter app first. Download the update archive to Downloads.
Check for local edits in the affected files before overwriting; save or commit
anything you wish to keep. The ZIP is incremental, not a standalone Flutter app.

```bash
cd ~/Desktop/Development/cuemap
git status -sb
unzip -o ~/Downloads/CueMap-Pro-Adaptive-Workspace.zip -d .
git diff --check
flutter pub get
flutter analyze --no-fatal-infos --no-fatal-warnings
flutter test
flutter run -d linux
```

Check the desktop window at full width and after resizing. Test a real team
assignment in Services → My schedule, including a pending invitation.

## Samsung Galaxy Tab A — native debug test

You can use the web installation first if disk space is limited. To build a
native debug APK, your Linux machine needs the Android SDK, Java and Flutter's
Android tooling. Connect the tablet with USB debugging enabled and authorized.

```bash
cd ~/Desktop/Development/cuemap
bash tools/prepare_android.sh
flutter doctor -v
flutter pub get
flutter devices
```

Choose the connected tablet's device ID from `flutter devices`, then run
`flutter run -d <device-id>` (replace the placeholder with that ID).
Alternatively:

```bash
flutter build apk --debug
adb devices
adb install -r build/app/outputs/flutter-apk/app-debug.apk
```

The setup script leaves an existing Android directory untouched. If one is
already present, inspect its package ID, launcher label/icon and Internet
permission instead of replacing it. Debug builds are for personal testing, not
store distribution. Test portrait and landscape, login, song roadmaps, schedule,
and live worship. Android SDK/Gradle may require extra storage.

## iPhone and Android home-screen web app

Once the update has been deployed by your existing GitHub Pages workflow
(`.github/workflows/deploy.yml`, triggered by pushes to main or manual dispatch),
open https://blessingmusona.github.io/cuemap/ from the device browser. On iPhone,
use Safari's Share → Add to Home Screen; on Android, use the browser's install
or Add to Home screen option if available. Sign in with your usual account.
This is the installed web experience, not an App Store or Play Store binary.
If a previously installed app displays an older version, close and reopen it
after deployment and refresh the site.

## Native iPhone build later

The existing iOS runner includes CueMap Pro's branding and has a minimum target
of iOS 15.0. A native build for your iPhone requires Xcode/macOS and valid signing.
It cannot be built directly on your Ubuntu laptop. No IPA or signed APK is
included in this update. The same Flutter UI is shared by all platforms.

## Validation status

Source-level review and archive validation are included. Flutter is not installed
in the packaging workspace, so native builds and widget tests must be run on your
development machine. The included tests cover schedule data isolation, response
callbacks, calendar filtering, phone layout, tab IDs and layout resizing.
