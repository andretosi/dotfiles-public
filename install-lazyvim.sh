#!/usr/bin/env bash
set -euo pipefail
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
source "$root/lib/setup.sh"
[[ $(uname -s) == Linux ]] || die "Run this installer in Bash on Linux or WSL."

case ${1:-} in
    -h|--help)
        printf 'Usage: %s [--defaults | --update-neovim]\n' "${0##*/}"
        exit ;;
    ""|--defaults|--update-neovim) (( $# <= 1 )) || die "Use one option at a time." ;;
    *) die "Unknown option: $1. Run with --help for usage." ;;
esac

confirm() {
    local answer
    while true; do
        read -r -p "$1 [Y/n] " answer || die "Cancelled."
        case $answer in
            ""|[yY]|[yY][eE][sS]) return 0 ;;
            [nN]|[nN][oO]) return 1 ;;
            *) printf 'Enter yes or no.\n' ;;
        esac
    done
}

custom=yes
everforest=yes
if [[ ${1:-} != --update-neovim ]]; then
    printf '%s\n' 'This installs LazyVim and its pinned plugins, plus any required tools you are missing.'
    printf '%s\n' 'An existing Neovim configuration is backed up if it is replaced.'
    if [[ ${1:-} != --defaults ]]; then
        [[ -t 0 ]] || die "Run interactively to choose options, or pass --defaults to install everything."
        confirm "Add Windows-style editing shortcuts (including Ctrl+F for search)?" || custom=no
        confirm "Use the Everforest theme?" || everforest=no
    fi
    printf 'Windows-style shortcuts: %s. Everforest: %s.\n' "$custom" "$everforest"
fi

bin="$HOME/.local/bin"
original_path=$PATH
export PATH="$bin:$PATH"

usable_nvim() {
    "$1" --headless -u NONE -i NONE -n \
        '+lua if vim.fn.has("nvim-0.12") == 0 or not jit then vim.cmd("cquit 1") end' +qa
}

download() {
    curl -fLsS --retry 3 -o "$stage/download" "$1"
    (cd -- "$stage" && printf '%s  download\n' "$2" | sha256sum -c -)
}

neovim_arch() {
    case $(uname -m) in
        x86_64) arch=x86_64 ;;
        aarch64|arm64) arch=arm64 ;;
        *) die "Install Neovim 0.12 or newer with LuaJIT for $(uname -m), then try again." ;;
    esac
}

install_neovim() {
    local version=$1 checksum=$2 apps="$HOME/.local/share/dotfiles-tools" dest
    download "https://github.com/neovim/neovim/releases/download/v$version/nvim-linux-$arch.tar.gz" "$checksum"
    mkdir -p -- "$apps" "$bin"
    dest=$(mktemp -d -- "$apps/nvim-$version.XXXXXXXX")
    tar -xzf "$stage/download" -C "$dest" --strip-components=1
    usable_nvim "$dest/bin/nvim"
    if [[ -e $bin/nvim || -L $bin/nvim ]]; then backup "$bin/nvim"; fi
    ln -s -- "$dest/bin/nvim" "$bin/nvim"
    hash -r
}

if [[ ${1:-} == --update-neovim ]]; then
    if have apk; then
        die "On Alpine Linux, update Neovim with your package manager (apk upgrade neovim)."
    fi
    neovim_arch
    for tool in curl python3 tar gzip sha256sum; do
        have "$tool" || die "Install $tool with your system package manager, then run this update again."
    done
    release=$(curl -fLsS --retry 3 "https://api.github.com/repos/neovim/neovim/releases/latest" |
        python3 -c '
import json, re, sys
release = json.load(sys.stdin)
tag = release.get("tag_name", "")
asset = f"nvim-linux-{sys.argv[1]}.tar.gz"
for item in release.get("assets", []):
    digest = item.get("digest") or ""
    if (item.get("name") == asset and re.fullmatch(r"v[0-9]+\.[0-9]+\.[0-9]+", tag)
            and re.fullmatch(r"sha256:[a-f0-9]{64}", digest)):
        print(tag[1:], digest[7:])
        break
else:
    sys.exit(f"Could not find a stable Neovim release with a SHA-256 digest for {asset}.")
' "$arch")
    read -r version checksum <<< "$release"
    if have nvim && usable_nvim nvim; then
        current=$(DOTFILES_NVIM_RELEASE="$version" nvim --clean --headless \
            '+lua if vim.version.cmp(vim.version(), vim.env.DOTFILES_NVIM_RELEASE) >= 0 then io.write(tostring(vim.version())) end' +qa)
        if [[ -n $current ]]; then
            printf 'Neovim %s is already installed (latest stable release: %s).\n' "$current" "$version"
            exit 0
        fi
    fi
    stage=$(mktemp -d)
    trap 'rm -rf -- "$stage"' EXIT
    install_neovim "$version" "$checksum"
    append_once "$HOME/.bashrc" 'export PATH="$HOME/.local/bin:$PATH"'
    printf 'Installed Neovim %s at %s/nvim. Open a new Bash session to use it.\n' "$version" "$bin"
    exit 0
fi

missing=()
for tool in git curl cc make rg xclip tar gzip unzip sha256sum diff; do
    have "$tool" || missing+=("$tool")
done
if (( ${#missing[@]} )); then
    printf 'Missing dependencies: %s\n' "${missing[*]}"
    common="git make ripgrep xclip tar gzip unzip diffutils"
    # Use the installed curl on Fedora (it may be the curl-minimal variant).
    have curl || common+=" curl"
    install_packages "$common build-essential coreutils" "$common gcc coreutils" \
        "$common gcc coreutils" "$common gcc coreutils" "$common build-base coreutils"
fi

config=${XDG_CONFIG_HOME:-"$HOME/.config"}
app=${NVIM_APPNAME:-nvim}
[[ $app != */* && $app != . && $app != .. ]] || die "NVIM_APPNAME must be a single directory name."
mkdir -p -- "$config"
stage=$(mktemp -d -- "$config/.setup-lazyvim.XXXXXXXX")
trap 'rm -rf -- "$stage"' EXIT

if ! { have nvim && usable_nvim nvim; } || ! have tree-sitter; then
    if have apk; then
        # Alpine uses musl. Its native packages match the system runtime.
        install_packages "" "" "" "" "neovim tree-sitter-cli"
    else
        neovim_arch
        case $arch in
            x86_64) ts_arch=x64
                nvim_sha=474430d53e6264f6d6dd18db42d6dc9df3a1b56ca9e88a325bbf860e1a811d87
                ts_sha=7ed56d152c52437397b9fcaa43cf341f49933cecc1ca291843f0d347c6e2cb3a ;;
            arm64) ts_arch=arm64
                nvim_sha=8f1f64a0bdb97247034038c3823c6cbad5bdf9ecd5751b85494b71c3ee04c815
                ts_sha=34fcc5c4fa7bdd2058a2a45a03b6eb9a49b03a93b6d52ec750f99b1516d98d33 ;;
        esac
        mkdir -p -- "$bin"
        if ! { have nvim && usable_nvim nvim; }; then
            install_neovim 0.12.6 "$nvim_sha"
        fi
        if ! have tree-sitter; then
            download "https://github.com/tree-sitter/tree-sitter/releases/download/v0.27.2/tree-sitter-linux-$ts_arch.gz" "$ts_sha"
            gzip -dc "$stage/download" > "$stage/tree-sitter"
            chmod +x "$stage/tree-sitter"
            "$stage/tree-sitter" --version
            if [[ -e $bin/tree-sitter || -L $bin/tree-sitter ]]; then backup "$bin/tree-sitter"; fi
            install -m 755 "$stage/tree-sitter" "$bin/tree-sitter"
        fi
    fi
fi
have nvim && usable_nvim nvim || die "Neovim 0.12 or newer with LuaJIT is required."
tree-sitter --version >/dev/null
if [[ $(PATH="$original_path" command -v nvim || true) != "$(command -v nvim)" ||
      $(PATH="$original_path" command -v tree-sitter || true) != "$(command -v tree-sitter)" ]]; then
    append_once "$HOME/.bashrc" 'export PATH="$HOME/.local/bin:$PATH"'
fi

# Load the new config first, keeping the old config in place if restoration fails.
cp -a -- "$root/ubuntu-24.04/lazyvim" "$stage/$app"
if [[ $custom == no ]]; then
    rm -- "$stage/$app/lua/config/keymaps.lua" "$stage/$app/lua/plugins/windows-keymaps.lua"
fi
if [[ $everforest == no ]]; then
    rm -- "$stage/$app/lua/plugins/colorscheme.lua"
fi
# Compile parsers and finish formatter installs in the verification process.
bootstrap="$stage/$app/lua/plugins/dotfiles-bootstrap.lua"
cat > "$bootstrap" <<'LUA'
return {
  { "mason-org/mason.nvim", build = false },
  { "nvim-treesitter/nvim-treesitter", build = false },
}
LUA
# lazy.nvim can rewrite the lockfile while installing the initial plugin specs.
# Restore the original pins in a second process before checking the result.
(cd -- "$stage" && XDG_CONFIG_HOME="$stage" nvim --headless -i NONE --cmd 'set eventignore+=User' +qa)
cp -- "$root/ubuntu-24.04/lazyvim/lazy-lock.json" "$stage/$app/lazy-lock.json"
(cd -- "$stage" && XDG_CONFIG_HOME="$stage" nvim --headless -i NONE --cmd 'set eventignore+=User' '+Lazy! restore' +qa)
rm -- "$bootstrap"
(cd -- "$stage" && XDG_CONFIG_HOME="$stage" DOTFILES_VERIFY="$root/lib/check-lazyvim.lua" \
    DOTFILES_LOCK="$root/ubuntu-24.04/lazyvim/lazy-lock.json" DOTFILES_EVERFOREST="$everforest" nvim --headless -i NONE \
    --cmd 'set eventignore+=User' '+lua dofile(vim.env.DOTFILES_VERIFY)' +qa)
if [[ -d $config/$app ]] && diff -qr -- "$stage/$app" "$config/$app" >/dev/null; then
    printf 'LazyVim is already configured.\n'
else
    if [[ -e $config/$app || -L $config/$app ]]; then backup "$config/$app"; fi
    mv -- "$stage/$app" "$config/$app"
    printf 'LazyVim is ready in %s.\n' "$config/$app"
fi
if [[ $app == nvim ]]; then
    printf '%s\n' 'Open a new Bash session and run nvim with no arguments to see the LazyVim dashboard.'
else
    printf 'Open a new Bash session and run NVIM_APPNAME=%q nvim to see the LazyVim dashboard.\n' "$app"
fi
