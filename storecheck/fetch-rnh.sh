#!/bin/sh
# Fetches react-native-health 1.19.0 from npm into .rnh/, which git ignores. Its code is MIT licensed
# and is compared against, never copied into this repository.
set -eu
cd "$(dirname "$0")"

url=https://registry.npmjs.org/react-native-health/-/react-native-health-1.19.0.tgz
want='IeF/YYWDKBkx3R89uk/zdF3Sql9Jj+okZBXTAC62FHE+Ef3CMN+ArL6D1SzFk/dc0qK+Q7mnZrmFDbTsftszxw=='
archive=.rnh/react-native-health-1.19.0.tgz

digest() { openssl dgst -sha512 -binary "$1" | openssl base64 -A; }

mkdir -p .rnh
if [ ! -f "$archive" ] || [ "$(digest "$archive")" != "$want" ]; then
  curl --fail --silent --show-error --location --output "$archive.part" "$url"
  got=$(digest "$archive.part")
  if [ "$got" != "$want" ]; then
    rm -f "$archive.part"
    echo "react-native-health 1.19.0: sha512 is $got, expected $want" >&2
    exit 1
  fi
  mv "$archive.part" "$archive"
fi

# Unpacked fresh each time, so that an edited copy is never compiled.
rm -rf .rnh/package
tar -xzf "$archive" -C .rnh package
echo "react-native-health 1.19.0 is in $(pwd)/.rnh/package, sha512 checked"
