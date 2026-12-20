#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

name=open-adb-manager
version=$(awk '/^version: / {split($2, parts, "+"); print parts[1]}' pubspec.yaml)
bundle=build/linux/x64/release/bundle
output="dist/$name-$version-linux-x64"

if [[ ! -x "$bundle/$name" || -z "$version" ]]; then
  echo 'Run flutter build linux --release first.' >&2
  exit 1
fi

if ! cmp -s "linux/$name.png" "$bundle/data/$name.png"; then
  echo 'The launcher icon changed. Rebuild the Linux bundle.' >&2
  exit 1
fi

stage=$(mktemp -d)
trap 'rm -rf -- "$stage"' EXIT

target="$stage/usr/lib/$name"
docs="$stage/usr/share/doc/$name"

mkdir -p "$target" "$docs" "$stage/usr/bin" "$stage/DEBIAN" dist
cp -a "$bundle/." "$target/"
cp LICENSE docs/START.txt "$target/"
tar -czf "$output.tar.gz" -C "$target" .

install -Dm644 linux/packaging/org.openadb.manager.desktop \
  "$stage/usr/share/applications/org.openadb.manager.desktop"
install -Dm644 linux/open-adb-manager.png \
  "$stage/usr/share/icons/hicolor/256x256/apps/org.openadb.manager.png"
install -m644 LICENSE "$docs/copyright"
ln -s "../lib/$name/$name" "$stage/usr/bin/$name"

cat >"$stage/DEBIAN/control" <<EOF
Package: $name
Version: $version
Section: utils
Priority: optional
Architecture: amd64
Maintainer: Open ADB Manager contributors
Depends: libc6 (>= 2.34), libstdc++6, libgtk-3-0t64 | libgtk-3-0, libgles2, libegl1, libwayland-egl1, libepoxy0
Recommends: adb
Suggests: fastboot, scrcpy
Description: Desktop Android package manager
 Manage apps, install APKs and inspect Android devices over USB or Wi-Fi.
EOF

dpkg-deb --build --root-owner-group "$stage" "$output.deb"
dpkg-deb --info "$output.deb"
