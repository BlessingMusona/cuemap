#!/usr/bin/env bash
# Generate the missing Android runner without replacing any existing platform.
set -euo pipefail
root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root"

if [[ -e android || -L android ]]; then
  echo "Android already exists. No files were changed."
  exit 0
fi
command -v flutter >/dev/null || { echo "Flutter must be on PATH."; exit 1; }
command -v python3 >/dev/null || { echo "Python 3 is required."; exit 1; }
[[ -f pubspec.yaml ]] || { echo "Cannot find CueMap Pro project."; exit 1; }

tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
flutter create --platforms=android --org com.cuemap --project-name cuemap --no-pub "$tmp/cuemap"

python3 - "$tmp/cuemap/android" "$root/tools/android-icons" <<'PY'
import pathlib
import re
import shutil
import sys
import xml.etree.ElementTree as ET

android, icons = map(pathlib.Path, sys.argv[1:])
main = android / "app/src/main"
manifest = main / "AndroidManifest.xml"
source = manifest.read_text(encoding="utf-8")
namespace = "{http://schemas.android.com/apk/res/android}"
tree = ET.fromstring(source)
application = tree.find("application")
if application is None or not application.get(namespace + "label"):
    raise SystemExit("Unexpected Android manifest: not installing runner.")
source, matches = re.subn(r'android:label="[^"]+"', 'android:label="CueMap Pro"', source, count=1)
if matches != 1:
    raise SystemExit("Could not set app label.")
if not any(p.get(namespace + "name") == "android.permission.INTERNET" for p in tree.findall("uses-permission")):
    source, matches = re.subn(r'<application\b', '<uses-permission android:name="android.permission.INTERNET" />\n    <application', source, count=1)
    if matches != 1:
        raise SystemExit("Could not add network permission.")
ET.fromstring(source)
manifest.write_text(source, encoding="utf-8")
for density in ("mdpi", "hdpi", "xhdpi", "xxhdpi", "xxxhdpi"):
    target = main / "res" / f"mipmap-{density}" / "ic_launcher.png"
    target.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(icons / f"mipmap-{density}" / "ic_launcher.png", target)
gradle = [p for p in (android / "app").glob("build.gradle*") if p.is_file()]
if not any(re.search(r'applicationId\s*=?\s*["\']com\.cuemap\.cuemap["\']', p.read_text()) for p in gradle):
    raise SystemExit("Unexpected application ID: not installing runner.")
PY

# A temporary runner must not carry machine-specific SDK settings.
rm -f -- "$tmp/cuemap/android/local.properties"
# Copy as a new directory only; never modify an existing Android project.
if [[ -e android || -L android ]]; then
  echo "Android appeared during setup; no files were changed."
  exit 1
fi
cp -a "$tmp/cuemap/android" "$root/android"
echo "CueMap Pro Android runner created (com.cuemap.cuemap)."
echo "Next: flutter pub get; flutter doctor -v; flutter devices"
