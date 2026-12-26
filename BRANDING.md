# CueMap Pro — Flaqo Studios branding

This cumulative Phase 20 package includes the approved Pro dashboard,
team-account provisioning, Share/About pages and the new product identity.

- Public app name: CueMap Pro
- Developer: Blessing Musona
- Publisher: Flaqo Studios
- Copyright notice: © 2026 Blessing Musona and Flaqo Studios. All rights reserved.

Branding is shared by Flutter's About, login, window title, share text,
navigation and membership flows. Web title/PWA name and author/publisher
metadata, Linux window title, Windows product/file metadata and company name,
and iOS/macOS bundle display names and copyright notices have been updated.
The macOS product bundle becomes CueMap Pro.app; the test host path was updated
as well.

## Cue Wave visual identity

The approved C-shaped waveform is the official mark, using charcoal #202227
and amber #E8AD59. The source vector is assets/branding/cue_wave.svg. The
included PNG is used by a shared Flutter widget in the sign-in, loading,
sidebar, mobile header and About screens. The artwork is also supplied as
native icon resources for iOS, macOS, Windows and web (including maskable
icons), and the Linux window loads its copy from the bundled Flutter assets.
iOS has a matching native launch screen. Settings stays pinned below the
scrollable desktop navigation in both shared and personal workspaces.

The update includes lib/app_brand.dart and lib/app_info.dart together so it
also repairs the missing branding constants from the earlier sidebar update.

### Apply to Phase 20

Back up or commit your local changes before overwriting project files.

    unzip -o ~/Downloads/CueMap-Pro-CueWave-Update.zip -d .
    flutter pub get
    flutter analyze lib
    flutter test test/cue_wave_brand_test.dart test/phase20_ui_test.dart
    flutter run -d linux

No icon generator or additional Dart dependency is necessary to build; the
assets are already included. To regenerate icons later, use
`python3 tools/generate_cue_wave_icons.py` with Inkscape and ImageMagick
installed.

For an optional Linux app-menu entry, first build the release binary using
`flutter build linux --release`, then run
`bash tools/install_linux_launcher.sh`. This creates a per-user launcher and
icon; it does not alter system files and refuses to overwrite a different
existing launcher. Rebuilding the release bundle updates the executable the
launcher points to.

Web/OS icon caches may keep the old icon until the web app is refreshed or
the updated package is rebuilt and reinstalled. Flutter runtime/build tests
must be run locally because Flutter is not installed in the preparation
environment.

The Dart package name, Windows/Linux executable filenames, application/bundle
IDs, Supabase accounts and backend identifiers, storage keys, GitHub Pages
URL and workflows remain unchanged. No new dependency or SQL migration is
necessary for branding. If Phase 20 account provisioning is not yet installed,
follow PHASE20.md for the existing migration and Edge Function; do not change
or re-create existing accounts just to rename the app.

Store-facing publisher names and the legal developer account identity in
App Store Connect or other stores must be configured separately. Native build
and storefront publication were not performed by this patch. No Android
runner exists in the supplied checkpoint.
