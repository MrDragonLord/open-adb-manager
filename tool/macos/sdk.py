"""Prepare the macOS platform directory used by xtool on x86-64 Linux."""

import hashlib
import json
import lzma
import plistlib
import struct
import subprocess
import sys
import xml.etree.ElementTree as element_tree
import zlib
from pathlib import Path
from typing import BinaryIO

SDK_HASH = "debe353b27a13cd678b26ab216a040acf07b62c0639d8ac522df4ca07d121eb2"
TOOLS_HASH = "a1486ac20337956d9553de7c4cc6bf58fe7bd1ad7c1d76dec68901c96fb4572e"
PACKAGES = {
    "CLTools_macOSNMOS_SDK.pkg": SDK_HASH,
    "CLTools_Executables_Universal.pkg": TOOLS_HASH,
}


def unpack_payload(source: BinaryIO, output: BinaryIO) -> None:
    """Read the Payload entry from XAR and stream its pbzx blocks to cpio."""
    magic, header, _, size, _, _ = struct.unpack(">4sHHQQI", source.read(28))
    if magic != b"xar!":
        raise ValueError("Invalid package header")

    source.seek(header)
    toc = element_tree.fromstring(zlib.decompress(source.read(size)))
    payload = next(node for node in toc.iter("file") if node.findtext("name") == "Payload")
    start = header + size + int(payload.findtext("data/offset"))
    end = start + int(payload.findtext("data/length"))

    source.seek(start)
    if source.read(4) != b"pbzx":
        raise ValueError("Unsupported payload format")

    block_size = struct.unpack(">Q", source.read(8))[0]

    while source.tell() < end:
        length, stored = struct.unpack(">QQ", source.read(16))
        chunk = source.read(stored)

        if chunk.startswith(b"\xfd7zXZ"):
            chunk = lzma.decompress(chunk)

        if length > block_size or length != len(chunk):
            raise ValueError("Invalid payload length")

        output.write(chunk)


def extract(packages: Path, destination: Path) -> Path:
    destination.mkdir(parents=True, exist_ok=True)

    for name, digest in PACKAGES.items():
        with (packages / name).open("rb") as source:
            if hashlib.file_digest(source, "sha256").hexdigest() != digest:
                raise ValueError(f"Unexpected digest for {name}")

            source.seek(0)
            command = [
                "cpio",
                "--quiet",
                "--extract",
                "--make-directories",
                "--no-absolute-filenames",
                "--no-preserve-owner",
                "*/SDKs/*",
                "*/usr/lib/swift/*",
                "*/usr/lib/clang/*",
            ]

            with subprocess.Popen(command, cwd=destination, stdin=subprocess.PIPE) as archive:
                with archive.stdin as output:
                    unpack_payload(source, output)

                if archive.wait() != 0:
                    raise RuntimeError(f"Could not extract {name}")

    return destination / "Library/Developer/CommandLineTools"


def create_platform(tools: Path, root: Path) -> None:
    sdk = tools / "SDKs/MacOSX26.5.sdk"
    settings = json.loads((sdk / "SDKSettings.json").read_text())
    version = sdk / "System/Library/CoreServices/SystemVersion.plist"
    developer = root / "Contents/Developer"
    platform = developer / "Platforms/MacOSX.platform"
    platform_dev = platform / "Developer"
    toolchain = developer / "Toolchains/XcodeDefault.xctoolchain"

    for folder in ["SDKs", "usr/lib", "Library/Frameworks"]:
        (platform_dev / folder).mkdir(parents=True, exist_ok=True)

    toolchain.mkdir(parents=True, exist_ok=True)
    (toolchain / "usr").symlink_to(tools / "usr")
    (platform_dev / "SDKs/MacOSX.sdk").symlink_to(sdk)

    info = {
        "CFBundleIdentifier": "com.apple.platform.macosx",
        "CFBundleName": "macosx",
        "CFBundlePackageType": "PLAT",
        "Name": "macosx",
        "Type": "Platform",
        "Identifier": "com.apple.platform.macosx",
        "Description": "macOS",
        "FamilyName": "macOS",
        "FamilyIdentifier": "macOS",
        "Version": settings["Version"],
        "IsDeploymentPlatform": True,
        "DefaultProperties": {
            "PLATFORM_NAME": "macosx",
            "DEPLOYMENT_TARGET_SETTING_NAME": "MACOSX_DEPLOYMENT_TARGET",
            "MACOSX_DEPLOYMENT_TARGET": "12.0",
            "SDKROOT": "macosx",
            "ARCHS": "$(ARCHS_STANDARD)",
            "ARCHS_STANDARD": "arm64 x86_64",
            "VALID_ARCHS": "arm64 x86_64",
            "SWIFT_PLATFORM_TARGET_PREFIX": "macosx",
            "SUPPORTED_PLATFORMS": "macosx",
            "SWIFT_PLATFORM_TARGET_PREFIX[sdk=macosx*]": "macosx",
            "SUPPORTED_PLATFORMS[sdk=macosx*]": "macosx",
            "PLATFORM_PREFERRED_ARCH": "arm64",
        },
    }

    (platform / "Info.plist").write_bytes(plistlib.dumps(info))
    (platform / "version.plist").write_bytes(version.read_bytes())


if __name__ == "__main__":
    packages, output_dir = (Path(arg).resolve() for arg in sys.argv[1:])
    tools = extract(packages, output_dir / "clt")
    create_platform(tools, output_dir)
