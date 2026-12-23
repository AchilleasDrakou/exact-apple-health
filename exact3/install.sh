#!/bin/sh
# Copies the health module and its Swift core into an Exact 3 app.
set -eu

if [ $# -ne 1 ]; then
  echo "usage: sh install.sh <app folder>" >&2
  exit 2
fi

case $1 in
  /*) app=$1 ;;
  *) app=./$1 ;;
esac
here=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
core=$here/../Sources/AppleHealthCore
target=$app/modules/health

if [ ! -f "$app/app.json" ]; then
  echo "No app.json in $app. Give the folder of an Exact 3 app." >&2
  exit 1
fi
if [ ! -f "$core/AppleHealth.swift" ]; then
  echo "The Swift core is missing. Run this from a full copy of exact-apple-health." >&2
  exit 1
fi
if [ -e "$target" ] || [ -L "$target" ]; then
  echo "$target already exists. Move it away first, then run this again." >&2
  exit 1
fi

mkdir -p "$app/modules"
mkdir "$target"
trap 'rm -rf "$target"' EXIT
trap 'exit 1' HUP INT TERM

package=$target/ios/SDK/AppleHealthCore
mkdir -p "$package/Sources/AppleHealthCore"
cp "$here/health/module.contract" "$target/"
cp "$here"/health/ios/*.swift "$target/ios/"
cp "$core"/*.swift "$package/Sources/AppleHealthCore/"
cp "$here/../LICENSE" "$package/"
cat > "$package/Package.swift" <<'SWIFT'
// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "AppleHealthCore",
  platforms: [.iOS(.v17)],
  products: [
    .library(name: "AppleHealthCore", targets: ["AppleHealthCore"])
  ],
  targets: [
    .target(name: "AppleHealthCore")
  ]
)
SWIFT
trap - EXIT HUP INT TERM

echo "Installed $target"
cat <<'TEXT'

Add this to app.json, with your own sentences:

  "packages": ["local/health"],
  "grants": ["device.health-read", "device.health-write"],
  "apple": {
    "permissions": {
      "NSHealthShareUsageDescription": "Why the app reads health data.",
      "NSHealthUpdateUsageDescription": "Why the app saves health data."
    }
  },
  "host": { "ios": { "minimumOS": "17.0" } }

If the app only reads, you can leave out device.health-write and
NSHealthUpdateUsageDescription. Then delete ios/Writes.swift, and in
module.contract the lines "requires device.health-write", saveHealthSamples,
saveHealthWorkout and deleteHealthSamples. Never pass write types when asking.

Exact 3 does not sign the HealthKit entitlement for a module yet. Until it does,
sign the app yourself with com.apple.developer.healthkit and a profile that
allows it. Without it every HealthKit request fails.
TEXT
