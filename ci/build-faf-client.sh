#!/usr/bin/env bash
set -euo pipefail

cd "$1"
archive=$2
version=$3

# The upstream Linux distribution can use the published Linux UID helper.
bash ./gradlew -Pversion="$version" -PjavafxPlatform=linux --no-daemon --console=plain \
  installDist -x downloadWindowsUid -x downloadMacOsUid

mkdir -p payload/faf-client/lib payload/faf-client/natives payload/faf-client/icons
find build/install -type f -name '*.jar' -exec install -m644 -t payload/faf-client/lib {} +
test -n "$(ls -A payload/faf-client/lib)"
install -m755 build/resources/native/faf-uid payload/faf-client/natives/faf-uid
install -m644 src/main/resources/steam_appid.txt LICENSE payload/faf-client/
cp src/media/appicon/*.png payload/faf-client/icons/
tar --sort=name --mtime=@0 --owner=0 --group=0 -C payload -czf "$archive" faf-client
