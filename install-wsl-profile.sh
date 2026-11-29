#!/usr/bin/env bash
set -euo pipefail
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
source "$root/lib/setup.sh"
settings=
preview=()
while (( $# )); do
    case $1 in
        --settings)
            (( $# >= 2 )) && [[ -n $2 ]] || die "--settings requires the path to settings.json."
            settings=$2
            shift ;;
        --dry-run) preview=(--dry-run) ;;
        -h|--help)
            printf 'Usage: %s [--settings PATH] [--dry-run]\n' "${0##*/}"
            exit ;;
        *) die "Unknown option: $1. Run with --help for usage." ;;
    esac
    shift
done

[[ -n ${WSL_DISTRO_NAME:-} ]] || die "Run this installer in the WSL distribution you want to configure."
have wslpath || die "wslpath is required to report the current directory to Windows Terminal."
if ! have python3; then
    (( ${#preview[@]} == 0 )) || die "Python 3 is required for the preview."
    printf 'Missing dependency: python3\n'
    install_packages python3 python3 python3 python python3
fi
if [[ -n $settings ]]; then
    location=("$settings")
else
    have powershell.exe || die "WSL interoperability with Windows PowerShell is required to find settings.json."
    win_local=$(powershell.exe -NoLogo -NoProfile -NonInteractive -Command \
        '[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false); [Environment]::GetFolderPath("LocalApplicationData")')
    [[ -n ${win_local%$'\r'} ]] || die "Could not find the Windows LocalAppData folder."
    location=(--local-appdata "$(wslpath -u "${win_local%$'\r'}")")
fi
python3 "$root/ubuntu-24.04/windows-terminal/restore.py" "${preview[@]}" --distro "$WSL_DISTRO_NAME" "${location[@]}"
(( ${#preview[@]} == 0 )) || exit 0

source_file="$root/ubuntu-24.04/shell/windows-terminal.bash"
target_dir="${XDG_CONFIG_HOME:-"$HOME/.config"}/terminal"
target="$target_dir/windows-terminal.bash"
mkdir -p -- "$target_dir"
if ! cmp -s -- "$source_file" "$target"; then
    if [[ -e $target || -L $target ]]; then backup "$target"; fi
    cp -- "$source_file" "$target"
fi
if [[ $target_dir == "$HOME/.config/terminal" ]]; then
    append_once "$HOME/.bashrc" 'source "$HOME/.config/terminal/windows-terminal.bash"'
else
    append_once "$HOME/.bashrc" 'source "${XDG_CONFIG_HOME:-$HOME/.config}/terminal/windows-terminal.bash"'
fi
printf 'The WSL profile is ready. Open a new pane in Windows Terminal.\n'
