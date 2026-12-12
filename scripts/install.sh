#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

source_app="dist/Zuno.app"
destination="/Applications/Zuno.app"
bundle_id="com.ruvp20.ion"

codesign --verify --strict --all-architectures "$source_app"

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
    mv "$destination" "$stage/Previous.app"
fi
if ! mv "$stage/Zuno.app" "$destination"; then
    if [[ -d "$stage/Previous.app" ]]; then mv "$stage/Previous.app" "$destination"; fi
    exit 1
fi
if [[ -d "$stage/Previous.app" ]]; then
    mv "$stage/Previous.app" "$stage/Zuno.app"
    /usr/bin/swift -e 'import Foundation
        try FileManager.default.trashItem(at: URL(fileURLWithPath: CommandLine.arguments[1]), resultingItemURL: nil)' "$stage/Zuno.app"
fi
rmdir "$stage"
echo "Installed $destination"
