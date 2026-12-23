#!/bin/sh
# Builds .build/StoreCheck.app for an arm64 simulator, without an Xcode project.
# Runs one compiler at a time, with at most two jobs.
set -eu
cd "$(dirname "$0")"

here=$(pwd)
out=$here/.build
theirs=$here/.rnh/package/RCTAppleHealthKit
target=arm64-apple-ios17.0-simulator
sdk=$(xcrun --sdk iphonesimulator --show-sdk-path)

./fetch-rnh.sh
rm -rf "$out"
mkdir -p "$out/objects" "$out/StoreCheck.app"

echo "1/4 AppleHealthCore, as its own module in Swift 6 mode"
xcrun --sdk iphonesimulator swiftc \
  -target "$target" -sdk "$sdk" -swift-version 6 -Onone -g -wmo -j 2 -enable-testing \
  -parse-as-library -module-name AppleHealthCore -module-cache-path "$out/cache" \
  -emit-module -emit-module-path "$out/AppleHealthCore.swiftmodule" \
  -emit-library -static -o "$out/libAppleHealthCore.a" \
  ../Sources/AppleHealthCore/*.swift

echo "2/4 react-native-health, unchanged, over the shim"
# -w: the warnings are about their code, which we do not change.
(
  cd "$out/objects"
  xcrun --sdk iphonesimulator clang \
    -target "$target" -isysroot "$sdk" -fobjc-arc -O0 -g -w \
    -I "$here/shim" -I "$theirs" -c "$theirs"/*.m
  xcrun --sdk iphonesimulator clang \
    -target "$target" -isysroot "$sdk" -fobjc-arc -O0 -g -Wall \
    -I "$here/shim" -I "$theirs" -c "$here"/shim/*.m
)

echo "3/4 the app"
# The simulator does not read entitlements from the signature. Xcode puts them in the program itself, as
# XML in __TEXT,__entitlements and as DER in __TEXT,__ents_der, and signs ad hoc without them. An ad hoc
# signature that holds a restricted entitlement such as HealthKit's can keep the app from launching.
# This does the same. `application-identifier` is there because Xcode adds it too.
set -- -Xlinker -sectcreate -Xlinker __TEXT -Xlinker __entitlements \
  -Xlinker "$here/StoreCheck.entitlements"
if derq=$(xcrun --find derq 2>/dev/null); then
  "$derq" query -f xml -i "$here/StoreCheck.entitlements" -o "$out/StoreCheck.der" --raw
  set -- "$@" -Xlinker -sectcreate -Xlinker __TEXT -Xlinker __ents_der -Xlinker "$out/StoreCheck.der"
else
  echo "derq not found: the program gets the XML entitlements only" >&2
fi
xcrun --sdk iphonesimulator swiftc \
  -target "$target" -sdk "$sdk" -swift-version 5 -Onone -g -wmo -j 2 \
  -parse-as-library -module-name StoreCheck -module-cache-path "$out/cache" \
  -I "$out" -I "$here/shim" -I "$theirs" \
  -import-objc-header "$here/shim/StoreCheck-Bridging-Header.h" \
  app/*.swift "$out"/objects/*.o "$out/libAppleHealthCore.a" \
  -framework Foundation -framework UIKit -framework SwiftUI -framework HealthKit \
  -framework CoreLocation "$@" \
  -o "$out/StoreCheck.app/StoreCheck"

echo "4/4 bundle and signature"
cp Info.plist "$out/StoreCheck.app/Info.plist"
plutil -convert binary1 "$out/StoreCheck.app/Info.plist"
codesign --force --sign - --timestamp=none "$out/StoreCheck.app"
codesign --verify --strict "$out/StoreCheck.app"
echo "built $out/StoreCheck.app"
