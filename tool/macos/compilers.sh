#!/usr/bin/env bash
# Build the two Linux-hosted precompilers used by the macOS release.
set -euo pipefail

output=$(realpath -m "${1:?Provide the compiler output directory}")
dart_revision=a1c36d80a694895d4174b7229251261d7d524d2d
jobs=${BUILD_JOBS:-1}
mkdir -p "$output"

if [[ -x "$output/gen_snapshot_arm64" && -x "$output/gen_snapshot_x64" ]]; then
  exit 0
fi

work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
cd "$work"
git init -q
git config core.sparseCheckout true
git remote add origin https://github.com/dart-lang/sdk.git
cat >.git/info/sparse-checkout <<'EOF'
/*
!/*/
/build/
/runtime/
/sdk/lib/
/tools/*.py
/tools/VERSION
/utils/
/third_party/double-conversion/
/third_party/boringssl/
/third_party/perfetto/
EOF

git fetch -q --filter=blob:none --depth 1 --no-tags origin "$dart_revision"
git -c advice.detachedHead=false checkout -q --detach FETCH_HEAD
test "$(git rev-parse HEAD)" = "$dart_revision"

# Only the native dependencies of //runtime/bin:gen_snapshot are needed.
fetch_sources() {
  local destination=$1 remote=$2 revision=$3

  grep -q "$revision" DEPS
  mkdir -p "$destination"
  curl -fsSL --retry 3 "$remote/+archive/$revision.tar.gz" -o source.tar.gz
  tar -xzf source.tar.gz -C "$destination"
}

fetch_sources third_party/zlib https://chromium.googlesource.com/chromium/src/third_party/zlib.git \
  3008c4b3a06bd65392c31db8846000a21e3d03c5
fetch_sources third_party/boringssl/src https://boringssl.googlesource.com/boringssl.git \
  c7eb007fd10627f1abb41a3e368b85e24cd20af9
fetch_sources third_party/icu https://chromium.googlesource.com/chromium/deps/icu.git \
  d578f2e8b7bd5938e21cfb6bf15c079e0aa5b738
fetch_sources third_party/perfetto/src https://chromium.googlesource.com/external/github.com/google/perfetto \
  13ce0c9e13b0940d2476cd0cff2301708a9a2e2b

# CIPD instances are pinned to this SDK's DEPS. GN reads both the package
# name and the exact instance from the stamp next to each unpacked tool.
fetch_tool() {
  local target=$1 name=$2 package=$3 instance=$4 digest=$5

  curl -fsSL --retry 3 "https://chrome-infra-packages.appspot.com/dl/$package/+/$instance" -o tool.zip
  echo "$digest  tool.zip" | sha256sum --check
  mkdir -p "$target/.versions"
  unzip -qo tool.zip -d "$target"
  printf '{"package_name":"%s","instance_id":"%s"}\n' "$package" "$instance" \
    >"$target/.versions/$name.cipd_version"
}

fetch_tool buildtools/gn gn gn/gn/linux-amd64 \
  QCZGtZlCMgYU4QZp7wY944UfI0qJ59lc1LSzsqEQ1wkC \
  402646b59942320614e10669ef063de3851f234a89e7d95cd4b4b3b2a110d709
fetch_tool buildtools/ninja ninja infra/3pp/tools/ninja/linux-amd64 \
  YUD4fWqXb4Xz0OauVp4OjmQvyyXPNg2dQoW6_V9DtPUC \
  6140f87d6a976f85f3d0e6ae569e0e8e642fcb25cf360d9d4285bafd5f43b4f5
fetch_tool buildtools/linux-x64/clang clang fuchsia/third_party/clang/linux-amd64 \
  031RUpMhjEJOpQoTA3tqiX0DLJY7jeTZq0cOPefULi0C \
  d37d515293218c424ea50a13037b6a897d032c963b8de4d9ab470e3de7d42e2d
fetch_tool buildtools/sysroot/linux sysroot fuchsia/third_party/sysroot/linux \
  dCkoVcYlgGIP_pmR61ZMIrSDgdrV81BtxcPeTRuyqlUC \
  74292855c62580620ffe9991eb564c22b48381dad5f3506dc5c3de4d1bb2aa55

# A sparse Git checkout skips gclient, which normally writes the GN
# argument declared in the pinned SDK's DEPS file.
printf 'build_devtools_from_source = false\n' >build/config/gclient_args.gni
python3 tools/generate_sdk_version_file.py

# Build the precompiler for a Linux host with the desktop macOS VM ABI.
# The release engine on macOS keeps timeline support and uses full pointers.
sed -i \
  -e '/^config("dart_os_config") {/,/^}/s/DART_TARGET_OS_LINUX/DART_TARGET_OS_MACOS/' \
  -e '/defines += \[ "DART_DISABLE_TIMELINE" \]/d' \
  runtime/BUILD.gn

for arch in x64 arm64; do
  out="out/macos-$arch"
  mkdir -p "$out"

  cat >"$out/args.gn" <<EOF
target_os = "linux"
target_cpu = "x64"
host_cpu = "x64"
dart_target_arch = "$arch"
dart_use_compressed_pointers = false
is_debug = false
dart_debug = false
is_release = false
is_product = true
dart_runtime_mode = "release"
dart_default_optimization_level = "2"
dart_component_kind = "static_library"
dart_lib_export_symbols = false
dart_version_git_info = true
verify_sdk_hash = true
dart_sdk_verification_hash = "${dart_revision:0:10}"
exclude_kernel_service = false
is_clang = true
dart_vm_code_coverage = false
dart_dynamic_modules = false
dart_sysroot = "debian"
EOF

  buildtools/gn/gn gen "$out" --root-target=//runtime/bin:gen_snapshot
  buildtools/ninja/ninja -C "$out" -j "$jobs" gen_snapshot
  install -m 755 "$out/exe.stripped/gen_snapshot" "$output/gen_snapshot_$arch"
done
