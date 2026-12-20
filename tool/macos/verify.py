"""Sanity checks for an unpacked macOS release on the Linux build host."""

import hashlib
import os
import plistlib
import struct
import sys
from pathlib import Path

CPUS = {0x01000007: "x64", 0x0100000C: "arm64"}
LC_BUILD_VERSION = 0x32
LC_CODE_SIGNATURE = 0x1D


def require(condition: bool, message: str) -> None:
    if not condition:
        raise ValueError(message)


def verify_pages(binary: bytes, start: int) -> None:
    """Compare the ad hoc CodeDirectory page hashes to the packaged bytes."""
    magic, _, count = struct.unpack_from(">III", binary, start)
    require(magic == 0xFADE0CC0, "Missing embedded signature")

    for index in range(count):
        kind, offset = struct.unpack_from(">II", binary, start + 12 + index * 8)
        if kind == 0:
            break
    else:
        raise ValueError("Missing CodeDirectory")

    directory = binary[start + offset :]
    magic, _, _, flags, hashes, _, _, slots, limit = struct.unpack_from(">9I", directory)
    length, algorithm, _, power = struct.unpack_from(">4B", directory, 36)
    require(magic == 0xFADE0C02 and flags & 2 != 0, "Expected ad hoc signing")
    require(algorithm == 2 and length == 32, "Expected SHA-256 page hashes")
    require(limit == start, "Incorrect signed range")
    size = 1 << power
    require(slots == (limit + size - 1) // size, "Incorrect page count")

    for number in range(slots):
        chunk = binary[number * size : min((number + 1) * size, limit)]
        position = hashes + number * length
        expected = directory[position : position + length]
        require(hashlib.sha256(chunk).digest() == expected, f"Invalid code page {number}")


def verify_macho(path: Path) -> None:
    require(os.access(path, os.X_OK), f"Missing executable bit on {path}")
    data = path.read_bytes()
    magic, count = struct.unpack_from(">II", data)
    require(magic == 0xCAFEBABE and count == 2, f"Expected a universal binary at {path}")
    remaining = set(CPUS)

    for index in range(count):
        cpu, _, offset, size, _ = struct.unpack_from(">5I", data, 8 + index * 20)
        remaining.remove(cpu)
        binary = data[offset : offset + size]
        magic, target, _, _, commands = struct.unpack_from("<5I", binary)
        require(magic == 0xFEEDFACF and target == cpu, f"Invalid Mach-O slice at {path}")
        position = 32
        macos = False
        signature = 0

        for _ in range(commands):
            command, length = struct.unpack_from("<II", binary, position)
            if command == LC_BUILD_VERSION:
                platform, minimum = struct.unpack_from("<II", binary, position + 8)
                macos = platform == 1 and minimum <= (12 << 16)
            elif command == LC_CODE_SIGNATURE:
                signature = struct.unpack_from("<I", binary, position + 8)[0]

            position += length

        require(macos, f"Unsupported platform or deployment target in {path}")
        require(signature > 0, f"Missing signature on {path}")
        verify_pages(binary, signature)

        if path.name == "App":
            abi = f" {CPUS[cpu]} macos no-compressed-pointers".encode()
            require(abi in binary, f"Wrong Dart VM target in {path}")
            require(b"_kDartSnapshotData" in binary, "Missing Flutter AOT data")
            require(b"_kDartSnapshotText" in binary, "Missing Flutter AOT instructions")

        if path.name == "OpenADBManager":
            require(
                b"@executable_path/../Frameworks\x00" in binary, "Missing framework search path"
            )
            require(
                b"@rpath/FlutterMacOS.framework/" in binary, "Missing Flutter engine dependency"
            )

        print(f"Checked {path.name} ({CPUS[cpu]})")


def verify(app: Path) -> None:
    root = app / "Contents"
    info = plistlib.loads((root / "Info.plist").read_bytes())
    require(info["CFBundleIdentifier"] == "org.openadb.manager", "Incorrect bundle identifier")
    verify_macho(root / "MacOS" / info["CFBundleExecutable"])

    for name in ("App", "FlutterMacOS"):
        framework = root / "Frameworks" / f"{name}.framework"
        require((framework / name).is_symlink(), f"Broken symlink for {name}")
        verify_macho(framework / name)

    resources = root / "Resources"
    icon = (resources / "AppIcon.icns").read_bytes()
    require(icon.startswith(b"icns"), "Missing icon")
    project = Path(__file__).resolve().parents[2]
    artwork = project / "macos/Runner/Assets.xcassets/AppIcon.appiconset"

    for size in (16, 32, 64, 128, 256, 512, 1024):
        require((artwork / f"app_icon_{size}.png").read_bytes() in icon, f"Stale {size}px icon")

    for language in ("en", "de", "es", "ru"):
        strings = resources / f"{language}.lproj/Localizable.strings"
        require(strings.is_file(), f"Missing {language} menu")

    assets = root / "Frameworks/App.framework/Resources/flutter_assets"
    for relative in ("AssetManifest.bin", "assets/device/catalog.dex", "assets/fonts/Inter.ttf"):
        require((assets / relative).is_file(), f"Missing {relative}")

    for path in app.rglob("*"):
        if path.is_symlink():
            require(path.resolve(strict=True).is_relative_to(app), f"External symlink at {path}")


if __name__ == "__main__":
    verify(Path(sys.argv[1]).resolve())
