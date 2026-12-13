set -eu
cd "$(dirname "$0")"
dir="$(mktemp -d "${TMPDIR:-/tmp}/Pulse-check.XXXXXX")"
trap 'rm -f "$dir/main.swift" "$dir/ui.html" "$dir/collect.py" "$dir/check"; rmdir "$dir"' EXIT
sed '/^let client=Client()/,$d' main.swift > "$dir/main.swift"
cat NativeFixture.swift >> "$dir/main.swift"
cp ui.html collect.py "$dir/"
swiftc -module-cache-path "$TMPDIR/pulse-swift-cache" Dock.swift Quota.swift "$dir/main.swift" -o "$dir/check"
HOME="$dir" "$dir/check"
