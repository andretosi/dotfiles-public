"""Restore the saved Windows Terminal settings for a WSL distribution."""
import argparse
import json
import os
import re
import shutil
import sys
import tempfile
from datetime import datetime
from pathlib import Path

# Skip quoted strings when removing JSONC comments and trailing commas.
STRING = r'"(?:\\.|[^"\\])*"'
COMMENTS = re.compile(STRING + r"|//[^\r\n]*|/\*.*?\*/", re.S)
COMMAS = re.compile(STRING + r"|,(?=\s*[]\}])")


def read_settings(raw):
    text = raw.decode("utf-8-sig")
    text = COMMENTS.sub(lambda m: m[0] if m[0].startswith('"') else " ", text)
    text = COMMAS.sub(lambda m: "" if m[0] == "," else m[0], text)
    return json.loads(text)


def target_profile(profiles, distro, active):
    wsl_sources = {"windows.terminal.wsl", "microsoft.wsl", "microsoft.terminal.wsl"}

    def matches(p):
        command = p.get("commandline", "")
        named = p.get("name", "").casefold() == distro.casefold()
        shell = re.search(r'(?:^|[\\/"])wsl(?:\.exe)?(?:"?\s|"?$)', command, re.I)
        arg = re.search(r'(?:^|\s)(?:-d|--distribution)(?:\s+|=)(?:"([^"]+)"|(\S+))', command, re.I)
        if shell and arg:
            return (arg[1] or arg[2]).casefold() == distro.casefold()
        source = p.get("source", "").casefold()
        return named and (not command or bool(shell) or source in wsl_sources
                          or source.startswith("canonicalgrouplimited.ubuntu"))

    candidates = [p for p in profiles if matches(p)]
    for p in profiles:
        if active and p.get("guid", "").casefold() == active.casefold():
            # A dynamic WSL profile can have a custom name. An explicit command
            # taking a different distribution always takes precedence over its source.
            if p in candidates or (not p.get("commandline") and p.get("source", "").casefold() in wsl_sources):
                return p
    candidates = [p for p in candidates if not p.get("hidden")]
    if len(candidates) == 1:
        return candidates[0]
    raise ValueError(f"Could not identify the profile for {distro}. Open that distribution directly "
                     "from the Windows Terminal profile menu and run the installer again.")


def merge(current, saved, distro, active):
    profile = target_profile(current["profiles"]["list"], distro, active)
    profile.update({k: v for k, v in saved["ubuntuProfile"].items() if k != "name"})
    for key in ("theme", "copyFormatting", "copyOnSelect"):
        current[key] = saved[key]
    for key, identity in (("actions", "id"), ("keybindings", "keys"), ("schemes", "name")):
        # Older versions can store an array of shortcuts in the keys field.
        replacements = [item[identity] for item in saved[key] if identity in item]
        current[key] = [item for item in current.get(key, [])
                        if item.get(identity) not in replacements and item not in saved[key]] + saved[key]
    return current


def discover(local, distro, active):
    installations = (
        ("Windows Terminal (packaged stable)", "Microsoft.WindowsTerminal_8wekyb3d8bbwe"),
        ("Windows Terminal Preview (packaged)", "Microsoft.WindowsTerminalPreview_8wekyb3d8bbwe"),
        ("Windows Terminal Canary (packaged)", "Microsoft.WindowsTerminalCanary_8wekyb3d8bbwe"),
    )
    paths = [(name, local / "Packages" / package / "LocalState" / "settings.json")
             for name, package in installations]
    paths.append(("Windows Terminal (standalone/unpackaged)",
                  local / "Microsoft/Windows Terminal/settings.json"))
    found = [(name, path) for name, path in paths if path.is_file()]
    if not found:
        raise ValueError("Open Windows Terminal once to create its settings.json file.")
    if len(found) == 1:
        return found[0][1]

    active_matches = []
    if active:
        for name, path in found:
            try:
                profiles = read_settings(path.read_bytes())["profiles"]["list"]
                profile = target_profile(profiles, distro, active)
                if profile.get("guid", "").casefold() == active.casefold():
                    active_matches.append((name, path))
            except (KeyError, OSError, ValueError):
                continue
    if len(active_matches) == 1:
        name, path = active_matches[0]
        print(f"Detected the active profile in {name}.")
        return path

    print("Several Windows Terminal settings files were found. Choose the installation "
          "you opened, or open its settings JSON from the Terminal menu and match the path below.")
    for i, (name, path) in enumerate(found, 1):
        print(f"  {i}. {name}\n     {path}")
    if not sys.stdin.isatty():
        raise ValueError("Select an installation interactively or pass --settings with its settings.json path.")
    answer = input("Choose an installation by number, or press Enter to cancel: ").strip()
    if not answer:
        raise ValueError("Cancelled. No settings were changed.")
    if not answer.isdecimal() or not 1 <= int(answer) <= len(found):
        raise ValueError("Invalid selection. No settings were changed.")
    return found[int(answer) - 1][1]


def restore(path, saved, distro, active, dry_run):
    raw = path.read_bytes()
    current = read_settings(raw)
    before = json.dumps(current, sort_keys=True)
    merge(current, saved, distro, active)
    if dry_run:
        print(f"Found the profile for {distro} in {path}. No settings were changed.")
        return
    if json.dumps(current, sort_keys=True) == before:
        print(f"The profile for {distro} is already configured.")
        return
    backup = path.with_name(path.name + datetime.now().strftime(".%Y%m%d-%H%M%S-%f.bak"))
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as tmp:
        tmp_path = Path(tmp.name)
    try:
        tmp_path.write_text(json.dumps(current, indent=4, ensure_ascii=False) + "\n", encoding="utf-8")
        shutil.copymode(path, tmp_path)
        if path.read_bytes() != raw:
            raise ValueError("settings.json changed during the restore. Run the installer again.")
        shutil.copy2(path, backup)
        os.replace(tmp_path, path)
    finally:
        tmp_path.unlink(missing_ok=True)
    print(f"Configured the profile for {distro}. Backup: {backup}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("settings", nargs="?", type=Path)
    group.add_argument("--local-appdata", type=Path, help="discover settings in this Windows directory")
    parser.add_argument("--distro", default=os.environ.get("WSL_DISTRO_NAME"))
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args()
    saved = json.loads(Path(__file__).with_name("settings.json").read_text(encoding="utf-8"))
    distro = args.distro or saved["ubuntuProfile"]["name"]
    active = os.environ.get("WT_PROFILE_ID", "")
    path = args.settings or discover(args.local_appdata, distro, active)
    restore(path, saved, distro, active, args.dry_run)


if __name__ == "__main__":
    try:
        main()
    except (KeyboardInterrupt, EOFError):
        sys.exit("\nCancelled.")
    except (ValueError, OSError, KeyError) as exc:
        sys.exit(str(exc))
