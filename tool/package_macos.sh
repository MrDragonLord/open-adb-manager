#!/usr/bin/env bash
# Build the complete universal app on Linux, including the Dart AOT snapshots.
set -euo pipefail

cd "$(dirname "$0")/.."

if [[ $(uname -sm) != 'Linux x86_64' ]]; then
  echo "Use an x86-64 Linux host or WSL for this build." >&2
  exit 1
fi

for tool in flutter dart swift swift-format curl python3 unzip zip cpio git; do
  command -v "$tool" >/dev/null || {
    echo "Missing command: $tool" >&2
    exit 1
  }
done

engine=95122026668d749d712dbdb069255e7385e5029f
version=$(flutter --version --machine | python3 -c 'import json,sys; print(json.load(sys.stdin)["engineRevision"])')

if [[ "$version" != "$engine" ]]; then
  echo "Use Flutter 3.50.3. The engine and the Dart compiler revisions must match." >&2
  exit 1
fi

cache=${XDG_CACHE_HOME:-$HOME/.cache}/open-adb-manager
key=$(sha256sum tool/macos/compilers.sh | cut -d' ' -f1)
compilers="$cache/precompilers/$key"
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
mkdir -p "$work/bin" "$cache/downloads"

download() {
  local name=$1 url=$2 hash=$3
  local output="$cache/downloads/$name"

  if ! echo "$hash  $output" | sha256sum --check --status 2>/dev/null; then
    curl -fsSL --retry 3 "$url" -o "$work/$name"
    echo "$hash  $work/$name" | sha256sum --check
    cp "$work/$name" "$output"
  fi
}

# The AppImage also supplies Darwin lipo. Extract it so WSL needs no FUSE.
xtool_url=https://github.com/xtool-org/xtool/releases/download/2.0.0-beta.4
download xtool-x86_64.AppImage "$xtool_url/xtool-x86_64.AppImage" \
  845b47a3860aa16108f3fab03c188b27a0964026a90cf0beb261103d0f05df9a

(
  cd "$work"
  install -m 755 "$cache/downloads/xtool-x86_64.AppImage" xtool
  ./xtool --appimage-extract >/dev/null
)

export XTOOL="$work/squashfs-root/AppRun"
darwin="$work/squashfs-root/usr/bin/xtool_XToolSupport.bundle/darwin-toolchain/bin"
ln -s "$darwin/lipo" "$work/bin/lipo"

sign_url=https://github.com/indygreg/apple-platform-rs/releases/download/apple-codesign/0.29.0
download rcodesign.tar.gz "$sign_url/apple-codesign-0.29.0-x86_64-unknown-linux-musl.tar.gz" \
  dbe85cedd8ee4217b64e9a0e4c2aef92ab8bcaaa41f20bde99781ff02e600002
tar -xzf "$cache/downloads/rcodesign.tar.gz" -C "$work/bin" \
  --strip-components=1 --wildcards '*/rcodesign'
export PATH="$work/bin:$PATH"

if [[ -z ${XTL_XCODE_APP:-} ]]; then
  packages=${APPLE_CLT_PACKAGES:-}
  if [[ -z "$packages" ]]; then
    packages="$work/packages"
    mkdir -p "$packages"
    url=https://swcdn.apple.com/content/downloads/33/19/140-17812-A_21ZLMMLY4E/zu3xwktttpoe71qiawhzgzvqss6rovawsa
    for name in CLTools_macOSNMOS_SDK.pkg CLTools_Executables_Universal.pkg; do
      curl -fsSL --retry 3 "$url/$name" -o "$packages/$name"
    done
  fi

  export XTL_XCODE_APP="$work/mac-platform"
  python3 tool/macos/sdk.py "$packages" "$XTL_XCODE_APP"
fi

# Use the host's terminal library when xtool invokes Swift on Ubuntu.
if [[ -f /lib/x86_64-linux-gnu/libtinfo.so.6 ]]; then
  export LD_PRELOAD="/lib/x86_64-linux-gnu/libtinfo.so.6${LD_PRELOAD:+:$LD_PRELOAD}"
fi

bash tool/macos/compilers.sh "$compilers"
engine_url="https://storage.googleapis.com/flutter_infra_release/flutter/$engine/darwin-x64-release"
download flutter-macos.zip "$engine_url/framework.zip" \
  242106823031f0f739ff83fc910d57d77887cf379f4d7645acf48202f3e63c27

slice=FlutterMacOS.xcframework/macos-arm64_x86_64
unzip -qo "$cache/downloads/flutter-macos.zip" "$slice/FlutterMacOS.framework/*" -d "$work"
frameworks="$work/$slice"
app="$frameworks/App.framework"
assets="$app/Versions/A/Resources/flutter_assets"

mkdir -p "$assets"
flutter pub get --enforce-lockfile
flutter gen-l10n
flutter build bundle --release --no-pub --target-platform darwin --asset-dir "$assets"

kernel=".dart_tool/flutter_build/$(cat "$assets/.last_build_id")/app.dill"
test -s "$kernel"
unlink "$assets/.last_build_id"

for cpu in arm64 x64; do
  "$compilers/gen_snapshot_$cpu" \
    --deterministic --snapshot_kind=app-aot-macho-dylib \
    --macho="$work/App-$cpu" --macho-object="$work/App-$cpu.o" \
    --macho-min-os-version=12.0 \
    --macho-rpath=@executable_path/Frameworks,@loader_path/Frameworks \
    --macho-install-name=@rpath/App.framework/App \
    "$kernel"

  LC_ALL=C grep -aFq " $cpu macos no-compressed-pointers" "$work/App-$cpu"
done

lipo -create "$work/App-arm64" "$work/App-x64" -output "$app/Versions/A/App"
chmod 755 "$app/Versions/A/App"
cp tool/macos/FrameworkInfo.plist "$app/Versions/A/Resources/Info.plist"
ln -s A "$app/Versions/Current"
ln -s Versions/Current/App "$app/App"
ln -s Versions/Current/Resources "$app/Resources"

swift-format lint --strict --recursive macos/xtool
dart run tool/package_macos.dart "$frameworks"
