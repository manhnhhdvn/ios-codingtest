"""Validate and compress the current unsigned application archive for CI."""

import argparse
import json
import plistlib
import re
import subprocess
from pathlib import Path
from zipfile import BadZipFile, ZipFile


APP_ID = "com.manhnguyen.WidgetLayout"
APP_PATH = "Products/Applications/WidgetLayout.app"
RESOURCE_BUNDLE = "WidgetModules_WidgetPresentation.bundle"
LOCALES = ("en", "vi", "ja")
SOURCE_RESOURCES = (
    Path(__file__).resolve().parents[2]
    / "WidgetModules/Sources/WidgetPresentation/Resources"
)
MAX_ZIP_BYTES = 50_000_000


class ValidationError(ValueError):
    pass


def require(condition, message):
    if not condition:
        raise ValidationError(message)


def read_plist(path):
    with path.open("rb") as source:
        return plistlib.load(source)


def read_strings(path):
    return json.loads(subprocess.check_output(
        ["plutil", "-convert", "json", "-o", "-", str(path)], text=True, stderr=subprocess.PIPE
    ))


def validate_archive(archive):
    require(archive.is_dir() and not archive.is_symlink(), "Missing archive directory")
    app = archive / APP_PATH
    bundle = app / RESOURCE_BUNDLE
    executable = app / "WidgetLayout"

    # Only the application and its current bundled resources are publishable.
    required_files = {
        Path("Info.plist"),
        Path(APP_PATH) / "Info.plist",
        Path(APP_PATH) / "WidgetLayout",
        Path(APP_PATH) / RESOURCE_BUNDLE / "Info.plist",
        *(Path(APP_PATH) / RESOURCE_BUNDLE / f"{locale}.lproj/Localizable.strings"
          for locale in LOCALES),
    }
    optional_files = {Path(APP_PATH) / "PkgInfo"}
    allowed_files = required_files | optional_files
    allowed_directories = {
        parent for file in allowed_files for parent in file.parents if parent != Path(".")
    }
    # Some Xcode versions leave an empty standard dSYMs directory.
    allowed_directories.add(Path("dSYMs"))
    entries = list(archive.rglob("*"))
    files = set()
    for entry in entries:
        relative = entry.relative_to(archive)
        require(not entry.is_symlink(), "Archive contains a symbolic link")
        if entry.is_dir():
            require(relative in allowed_directories, "Archive contains an unexpected directory")
        else:
            require(entry.is_file() and relative in allowed_files, "Archive contains an unexpected file")
            files.add(relative)
    require(required_files <= files, "Archive is missing an expected application file")

    properties = read_plist(archive / "Info.plist")["ApplicationProperties"]
    require(properties["ApplicationPath"] == "Applications/WidgetLayout.app", "Wrong archive application")
    require(properties["CFBundleIdentifier"] == APP_ID, "Wrong archive identifier")
    require(properties["Architectures"] == ["arm64"], "Wrong archive architecture")
    require(not properties.get("SigningIdentity") and not properties.get("Team"), "Archive has signing metadata")

    info = read_plist(app / "Info.plist")
    require(info["CFBundleIdentifier"] == APP_ID, "Wrong application identifier")
    require(info["CFBundleExecutable"] == "WidgetLayout", "Wrong application executable")
    require(info["MinimumOSVersion"] == "17.0", "Wrong minimum iOS version")
    require(info["CFBundleSupportedPlatforms"] == ["iPhoneOS"], "Wrong application platform")
    require(info["CFBundleLocalizations"] == list(LOCALES), "Wrong application locales")
    require(info["CFBundleDevelopmentRegion"] == "en", "Wrong development language")

    architectures = subprocess.check_output(
        ["xcrun", "lipo", "-archs", str(executable)], text=True, stderr=subprocess.PIPE
    ).split()
    require(architectures == ["arm64"], "Wrong executable architecture")
    build_info = subprocess.check_output(
        ["xcrun", "vtool", "-show-build", str(executable)], text=True, stderr=subprocess.PIPE
    )
    platforms = re.findall(r"^\s*platform\s+(\S+)\s*$", build_info, re.MULTILINE)
    require(platforms == ["IOS"], "Executable is not built for an iOS device")
    minimum_versions = re.findall(r"^\s*minos\s+(\S+)\s*$", build_info, re.MULTILINE)
    require(minimum_versions == ["17.0"], "Wrong executable minimum iOS version")
    signing = subprocess.run(["codesign", "--display", str(app)], capture_output=True, text=True)
    require(signing.returncode != 0 and "code object is not signed at all" in signing.stderr,
            "Application must be unsigned")

    expected_keys = set(read_strings(SOURCE_RESOURCES / "en.lproj/Localizable.strings"))
    require(len(expected_keys) == 16, "Wrong number of localization keys")
    require(read_plist(bundle / "Info.plist")["CFBundleDevelopmentRegion"] == "en",
            "Wrong resource bundle development language")
    for locale in LOCALES:
        relative = Path(f"{locale}.lproj/Localizable.strings")
        strings = read_strings(bundle / relative)
        require(strings == read_strings(SOURCE_RESOURCES / relative), "Bundled translation differs from source")
        require(set(strings) == expected_keys, "Localization keys differ by language")
        widget_format = strings["widget.label"]
        require(widget_format.count("%@") == 1 and "%" not in widget_format.replace("%@", ""),
                "Invalid localized widget label format")

    prohibited = (
        b"--ui-test-extended-palette", b"/Users/", b"/home/", b"\\Users\\",
        b".coordination/", b"Reference/Requirement.pdf", b"Reference.mov",
    )
    credential_pattern = re.compile(
        rb"-----BEGIN (?:[A-Z0-9]+ )*PRIVATE KEY-----|"
        rb"\b(?:AKIA|ASIA)[A-Z0-9]{16}\b|"
        rb"\b(?:gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{20,})\b"
    )
    for file in files:
        data = (archive / file).read_bytes()
        require(not any(marker in data for marker in prohibited), "Archive contains a local or Debug marker")
        require(not credential_pattern.search(data), "Archive contains a credential marker")

    print("Validated unsigned arm64 iOS archive (minimum iOS 17.0, en/vi/ja resources)")
    return files


def compress_archive(archive, destination, files):
    require(not destination.exists() and not destination.is_symlink(), "Archive zip already exists")
    subprocess.run(["ditto", "-c", "-k", "--norsrc", "--keepParent", str(archive), str(destination)],
                   check=True, capture_output=True)
    size = destination.stat().st_size
    require(0 < size <= MAX_ZIP_BYTES, "Compressed archive exceeds the 50 MB limit")
    expected = {f"{archive.name}/{file.as_posix()}" for file in files}
    expected_directories = {f"{archive.name}/"} | {
        f"{archive.name}/{directory.relative_to(archive).as_posix()}/"
        for directory in archive.rglob("*") if directory.is_dir()
    }
    with ZipFile(destination) as zipped:
        members = [item.filename for item in zipped.infolist() if not item.is_dir()]
        require(len(members) == len(expected) and set(members) == expected, "Unexpected compressed archive entries")
        require(all(item.filename in expected_directories for item in zipped.infolist() if item.is_dir()),
                "Unexpected compressed archive directories")
        require(zipped.testzip() is None, "Compressed archive failed its integrity check")
    print(f"Compressed archive: {size} bytes")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("destination", type=Path)
    args = parser.parse_args()
    try:
        files = validate_archive(args.archive)
        compress_archive(args.archive, args.destination, files)
    except ValidationError as error:
        raise SystemExit(str(error)) from None
    except (ValueError, OSError, KeyError, subprocess.CalledProcessError, BadZipFile):
        raise SystemExit("Archive validation or compression failed") from None


if __name__ == "__main__":
    main()
