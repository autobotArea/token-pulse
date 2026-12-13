set -eu
cd "$(dirname "$0")"
app="${1:-build/Token Pulse.app}"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp ui.html collect.py "$app/Contents/Resources/"
cp Info.plist "$app/Contents/"
swiftc -module-cache-path "$TMPDIR/pulse-swift-cache" Dock.swift Quota.swift main.swift -o "$app/Contents/MacOS/TokenPulse"
codesign -fs - "$app"
codesign --verify --strict "$app"
