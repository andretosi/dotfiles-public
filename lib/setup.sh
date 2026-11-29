# Shared by the two Bash installers.
set -euo pipefail

die() { printf '%s\n' "$*" >&2; exit 1; }
have() { command -v "$1" >/dev/null 2>&1; }

# The arguments select the package names for each supported family.
install_packages() {
    local -a elevate=() packages
    if (( EUID != 0 )); then
        have sudo || die "Install the required packages or run with sudo privileges."
        elevate=(sudo)
    fi
    if have apt-get; then
        read -ra packages <<< "$1"
        "${elevate[@]}" apt-get update
        "${elevate[@]}" apt-get install -y "${packages[@]}"
    elif have dnf; then
        read -ra packages <<< "$2"
        "${elevate[@]}" dnf install -y "${packages[@]}"
    elif have zypper; then
        read -ra packages <<< "$3"
        "${elevate[@]}" zypper --non-interactive install "${packages[@]}"
    elif have pacman; then
        read -ra packages <<< "$4"
        "${elevate[@]}" pacman -S --needed --noconfirm "${packages[@]}"
    elif have apk; then
        read -ra packages <<< "$5"
        "${elevate[@]}" apk add "${packages[@]}"
    else
        die "Unsupported package manager. Install the listed dependencies and run the installer again."
    fi
}

# Keep the original in a uniquely named sibling before replacing any user file.
backup() {
    local dir
    dir=$(mktemp -d -- "$(dirname -- "$1")/.dotfiles-backup.XXXXXXXX")
    mv -- "$1" "$dir/"
    printf 'Backup: %s/%s\n' "$dir" "$(basename -- "$1")"
}

append_once() {
    local file=$1 line=$2
    if ! grep -Fqx -- "$line" "$file" 2>/dev/null; then
        printf '\n%s\n' "$line" >> "$file"
    fi
}
