#!/usr/bin/env bash
# Run after flutter build linux --release. Installs a launcher for the existing
# release bundle for the current user only; no sudo and no backend changes.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
case "$(uname -m)" in
  x86_64) arch=x64 ;;
  aarch64) arch=arm64 ;;
  *) echo "Unsupported architecture; locate your Flutter release bundle manually." >&2; exit 1 ;;
esac
binary="$(pwd -P)/build/linux/$arch/release/bundle/cuemap"
if [[ ! -x "$binary" ]]; then
  echo "Run flutter build linux --release first." >&2
  exit 1
fi
python3 - "$binary" <<'PYTHON'
import os
from pathlib import Path
import shutil
import sys

binary = Path(sys.argv[1])
data = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share")
desktop = data / "applications/com.cuemap.cuemap.desktop"
icon = data / "icons/hicolor/512x512/apps/com.cuemap.cuemap.png"
# Refuse to overwrite a pre-existing launcher unless it is identical.
def exec_quote(path):
    value = str(path)
    if any(c in value for c in "\n\r"):
        raise SystemExit("Unsupported newline in file path.")
    value = value.replace("%", "%%")
    # Escape once for Exec argument quoting, then for desktop entry string syntax.
    value = "".join("\\" + c if c in '\\"$' + chr(96) else c for c in value)
    return '"' + value.replace("\\", "\\\\") + '"'

contents = (
    "[Desktop Entry]\nType=Application\nName=CueMap Pro\n"
    "Comment=Worship planning and live performance\n"
    f"Exec={exec_quote(binary)}\n"
    "Icon=com.cuemap.cuemap\nTerminal=false\n"
    "Categories=AudioVideo;Audio;\nStartupWMClass=com.cuemap.cuemap\n"
)
if desktop.exists() and desktop.read_text() != contents:
    raise SystemExit(f"Existing launcher at {desktop}; review it before replacing it.")
desktop.parent.mkdir(parents=True, exist_ok=True)
icon.parent.mkdir(parents=True, exist_ok=True)
shutil.copyfile("assets/branding/cue_wave.png", icon)
desktop.write_text(contents, encoding="utf-8")
print(f"Installed launcher: {desktop}")
PYTHON
