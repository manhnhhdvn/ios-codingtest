"""Validate and compress the current unsigned application archive for CI."""

import argparse
import hashlib
import json
import plistlib
import re
import subprocess
from pathlib import Path
from zipfile import BadZipFile, ZipFile


APP_ID = "com.manhnguyen.WidgetLayout"
APP_PATH = "Products/Applications/WidgetLayout.app"
FRAMEWORK_DEPENDENCIES = {
    "WidgetDomain": set(),
    "WidgetConfiguration": {"WidgetDomain"},
    "WidgetPresentation": {"WidgetDomain", "WidgetConfiguration"},
}
FRAMEWORKS_PATH = Path("Frameworks")
RESOURCE_FRAMEWORK = FRAMEWORKS_PATH / "WidgetPresentation.framework"
LOCALES = ("en", "vi", "ja")
SOURCE_RESOURCES = (
    Path(__file__).resolve().parents[2]
    / "Frameworks/WidgetPresentation/Resources"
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


def xcrun(*arguments):
    return subprocess.check_output(["xcrun", *arguments], text=True, stderr=subprocess.PIPE)


def install_name(module):
    return f"@rpath/{module}.framework/{module}"


def load_commands(executable):
    commands = {}
    for block in re.split(r"^Load command \d+\s*$", xcrun("otool", "-l", str(executable)), flags=re.MULTILINE)[1:]:
        command = re.search(r"^\s*cmd\s+(\S+)\s*$", block, re.MULTILINE)
        require(command is not None, "Malformed Mach-O load command")
        commands.setdefault(command.group(1), []).append(block)
    require(bool(commands), "Missing Mach-O load commands")
    return commands


def command_values(commands, kind, field):
    values = []
    for block in commands.get(kind, []):
        match = re.search(rf"^\s*{field}\s+(.+?)\s+\(offset \d+\)\s*$", block, re.MULTILINE)
        require(match is not None, "Malformed Mach-O path command")
        values.append(match.group(1))
    return values


def validate_system_library(name, sdk):
    require(name.startswith(("/System/Library/Frameworks/", "/usr/lib/"))
            and not {".", ".."}.intersection(name.split("/")), "Unexpected dynamic dependency")
    path = sdk / name.lstrip("/")
    stub = path.with_suffix(".tbd") if path.suffix == ".dylib" else Path(str(path) + ".tbd")
    require(stub.is_file() or path.is_file(), "Dynamic dependency is absent from the iOS SDK")


def validate_binary(bundle, executable, sdk, module=None):
    require(xcrun("lipo", "-archs", str(executable)).split() == ["arm64"], "Wrong executable architecture")
    build_info = xcrun("vtool", "-show-build", str(executable))
    platforms = re.findall(r"^\s*platform\s+(\S+)\s*$", build_info, re.MULTILINE)
    require(platforms == ["IOS"], "Executable is not built for an iOS device")
    minimum_versions = re.findall(r"^\s*minos\s+(\S+)\s*$", build_info, re.MULTILINE)
    require(minimum_versions == ["17.0"], "Wrong executable minimum iOS version")

    file_type = "DYLIB" if module else "EXECUTE"
    header = xcrun("otool", "-hv", str(executable))
    require(re.search(rf"^MH_MAGIC_64\s+ARM64\s+\S+\s+\S+\s+{file_type}\s", header, re.MULTILINE),
            "Wrong Mach-O file type")
    commands = load_commands(executable)
    require("LC_CODE_SIGNATURE" not in commands, "Executable must not contain a code signature")
    signing = subprocess.run(["codesign", "--display", str(bundle)], capture_output=True, text=True)
    require(signing.returncode != 0 and "code object is not signed at all" in signing.stderr,
            "Application and embedded frameworks must be unsigned")

    identifiers = command_values(commands, "LC_ID_DYLIB", "name")
    require(identifiers == ([install_name(module)] if module else []), "Wrong Mach-O install name")
    loader = command_values(commands, "LC_LOAD_DYLINKER", "name")
    require(loader == ([] if module else ["/usr/lib/dyld"]), "Unexpected dynamic linker")
    required_rpath = "@loader_path/.." if module else "@executable_path/Frameworks"
    rpaths = command_values(commands, "LC_RPATH", "path")
    require(required_rpath in rpaths and len(rpaths) == len(set(rpaths))
            and set(rpaths) <= {required_rpath, "/usr/lib/swift"}, "Missing or unexpected Mach-O runpath")
    require(not {"LC_REEXPORT_DYLIB", "LC_LOAD_UPWARD_DYLIB", "LC_LAZY_LOAD_DYLIB", "LC_DYLD_ENVIRONMENT"}
            .intersection(commands), "Unexpected dynamic loading command")

    local_names = {install_name(name) for name in FRAMEWORK_DEPENDENCIES}
    strong = command_values(commands, "LC_LOAD_DYLIB", "name")
    weak = command_values(commands, "LC_LOAD_WEAK_DYLIB", "name")
    require(not local_names.intersection(weak), "Embedded frameworks must be strong dependencies")
    local_dependencies = local_names.intersection(strong)
    if module:
        require(local_dependencies == {install_name(name) for name in FRAMEWORK_DEPENDENCIES[module]},
                "Wrong embedded framework dependency graph")
    else:
        # The Release linker may remove an unused direct link. Presentation's closure requires both other frameworks.
        require(install_name("WidgetPresentation") in local_dependencies, "Application misses presentation framework")
    for dependency in (*strong, *weak):
        if dependency not in local_names:
            validate_system_library(dependency, sdk)


def validate_archive(archive):
    require(archive.is_dir() and not archive.is_symlink(), "Missing archive directory")
    app = archive / APP_PATH
    bundle = app / RESOURCE_FRAMEWORK
    executable = app / "WidgetLayout"

    # Only the application and its current bundled resources are publishable.
    required_files = {
        Path("Info.plist"),
        Path(APP_PATH) / "Info.plist",
        Path(APP_PATH) / "WidgetLayout",
        *(Path(APP_PATH) / FRAMEWORKS_PATH / f"{module}.framework" / file
          for module in FRAMEWORK_DEPENDENCIES for file in ("Info.plist", module)),
        *(Path(APP_PATH) / RESOURCE_FRAMEWORK / f"{locale}.lproj/Localizable.strings"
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
    require(info["CFBundlePackageType"] == "APPL", "Wrong application bundle type")
    require(info["CFBundleExecutable"] == "WidgetLayout", "Wrong application executable")
    require(info["MinimumOSVersion"] == "17.0", "Wrong minimum iOS version")
    require(info["CFBundleSupportedPlatforms"] == ["iPhoneOS"], "Wrong application platform")
    require(info["CFBundleLocalizations"] == list(LOCALES), "Wrong application locales")
    require(info["CFBundleDevelopmentRegion"] == "en", "Wrong development language")

    sdk = Path(xcrun("--sdk", "iphoneos", "--show-sdk-path").strip())
    validate_binary(app, executable, sdk)
    for module in FRAMEWORK_DEPENDENCIES:
        framework = app / FRAMEWORKS_PATH / f"{module}.framework"
        metadata = read_plist(framework / "Info.plist")
        require(metadata["CFBundleIdentifier"] == f"com.manhnguyen.{module}", "Wrong framework identifier")
        require(metadata["CFBundlePackageType"] == "FMWK", "Wrong framework bundle type")
        require(metadata["CFBundleExecutable"] == module, "Wrong framework executable")
        require(metadata["MinimumOSVersion"] == "17.0", "Wrong framework minimum iOS version")
        require(metadata["CFBundleSupportedPlatforms"] == ["iPhoneOS"], "Wrong framework platform")
        require(metadata["CFBundleDevelopmentRegion"] == "en", "Wrong framework development language")
        require(metadata.get("CFBundleVersion") and metadata.get("CFBundleShortVersionString"),
                "Missing framework version")
        validate_binary(framework, framework / module, sdk, module)

    expected_keys = set(read_strings(SOURCE_RESOURCES / "en.lproj/Localizable.strings"))
    require(len(expected_keys) == 19, "Wrong number of localization keys")
    for locale in LOCALES:
        relative = Path(f"{locale}.lproj/Localizable.strings")
        strings = read_strings(bundle / relative)
        require(strings == read_strings(SOURCE_RESOURCES / relative), "Bundled translation differs from source")
        require(set(strings) == expected_keys, "Localization keys differ by language")
        for key in ("widget.label", "widget.delete"):
            widget_format = strings[key]
            require(widget_format.count("%@") == 1 and "%" not in widget_format.replace("%@", ""),
                    "Invalid localized widget label format")
        content = json.dumps(strings, sort_keys=True, ensure_ascii=False, separators=(",", ":")).encode()
        print(f"Verified {locale} localization SHA256: {hashlib.sha256(content).hexdigest()}")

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

    print("Validated unsigned arm64 iOS app and three dynamic frameworks (minimum iOS 17.0, en/vi/ja resources)")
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
