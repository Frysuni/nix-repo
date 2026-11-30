#!/usr/bin/env bash
set -euo pipefail

source_url=$1
package_dir=$2
work=$(mktemp -d)
cd "$work"
curl --fail --silent --show-error --location "$source_url" | tar --extract --gzip --strip-components=1
bun install --frozen-lockfile
(cd launcher && bun install --frozen-lockfile)
./scripts/prepare-linux-libnotify.sh
bun run launcher/scripts/prepare-linux-appimage-tools.cjs
bun run app:package
shopt -s nullglob
assets=(launcher/artifacts/*-linux-x64.AppImage)
test "${#assets[@]}" -eq 1
cp "${assets[0]}" "$package_dir/payload.AppImage"
