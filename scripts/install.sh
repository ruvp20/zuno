#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

source_app="dist/Zuno.app"
destination="/Applications/Zuno.app"
bundle_id="com.ruvp20.ion"

codesign --verify --strict --all-architectures "$source_app"
mkdir -p .build

if [[ -e "$destination" ]]; then
    installed_id=$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$destination/Contents/Info.plist")
    if [[ "$installed_id" != "$bundle_id" ]]; then
        echo "The app at $destination has a different bundle identifier." >&2
        exit 1
    fi
    installed_requirement=$(codesign -d -r- "$destination" 2>/dev/null | sed -n 's/^designated => //p')
    if [[ -z "$installed_requirement" ]] || ! codesign --verify --all-architectures -R "=$installed_requirement" "$source_app"; then
        echo "The build has a different signing identity. Build with the previous identity to retain permissions." >&2
        exit 1
    fi
fi

stage=$(mktemp -d /Applications/.zuno-install.XXXXXX)
ditto "$source_app" "$stage/Zuno.app"
codesign --verify --strict --all-architectures "$stage/Zuno.app"

# Stop just Zuno before replacing its bundle.
swift -e '
import AppKit
for app in NSRunningApplication.runningApplications(withBundleIdentifier: "com.ruvp20.ion") {
    guard app.terminate() else { exit(2) }
    let deadline = Date().addingTimeInterval(8)
    while !app.isTerminated && Date() < deadline { RunLoop.current.run(until: Date().addingTimeInterval(0.1)) }
    if !app.isTerminated { exit(3) }
}
'

if [[ -e "$destination" ]]; then
    backup=$(mktemp -d .build/previous-install.XXXXXX)
    mv "$destination" "$backup/Zuno.app"
fi
if ! mv "$stage/Zuno.app" "$destination"; then
    if [[ -n "${backup:-}" ]]; then mv "$backup/Zuno.app" "$destination"; fi
    exit 1
fi
rmdir "$stage"
echo "Installed $destination"
