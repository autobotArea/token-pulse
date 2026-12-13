set -eu
cd "$(dirname "$0")"
dir="$(mktemp -d "${TMPDIR:-/tmp}/Pulse-check.XXXXXX")"
trap 'rm -rf -- "$dir"' EXIT
sed '/^let client=Client()/,$d' main.swift > "$dir/main.swift"
cat NativeFixture.swift >> "$dir/main.swift"
cp ui.html collect.py "$dir/"
swiftc -D PULSE_TEST -module-cache-path "$TMPDIR/pulse-swift-cache" Dock.swift Quota.swift "$dir/main.swift" -o "$dir/check"
mkdir "$dir/home"
HOME="$(cd "$dir/home" && pwd -P)" "$dir/check"
