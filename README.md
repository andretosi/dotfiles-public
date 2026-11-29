# Dotfiles for LazyVim and Windows Terminal

Set up LazyVim on Linux or WSL, and optionally apply the matching Windows Terminal profile on Windows. The two installers run independently.

## Get the files

Run these commands in Bash on Linux or inside the WSL distribution you want to configure. Use a Linux directory such as your home directory for the checkout.

```bash
git clone https://github.com/andretosi/dotfiles-public.git
cd dotfiles-public
```

Git is enough to clone the public repository. For a fork or another copy, use its URL.

## Install LazyVim

```bash
bash install-lazyvim.sh
```

The installer explains the setup and asks two questions before making changes. Both default to **yes**.

- **Windows-style editing shortcuts** include copy/paste and selection mappings, redo with Ctrl+Y, and search with Ctrl+F. Choose no to keep LazyVim's usual mappings.
- **Everforest** is an optional color scheme. Choose no to use LazyVim's default theme.

To accept both defaults in one command, run `bash install-lazyvim.sh --defaults`.

The installer checks for Neovim 0.12 or newer with LuaJIT and reuses a compatible installation. If needed, it installs Neovim and the Tree-sitter CLI for Linux x86-64 or ARM64 and verifies the downloads against their SHA-256 checksums. It stages the editor configuration, installs LazyVim and its pinned plugins, and verifies the plugin revisions, the default parsers and the default formatters. If the new configuration differs, it backs up your existing configuration beside it and prints the backup path. Open a new Bash session and run `nvim` when it finishes.

The default configuration path is `~/.config/nvim`. To try it alongside an existing setup, run `NVIM_APPNAME=dotfiles-nvim bash install-lazyvim.sh`, then start it with `NVIM_APPNAME=dotfiles-nvim nvim`.

### Check what opens

Run `nvim` without a filename to see the LazyVim dashboard, with entries such as **Find File** and **New File**. Press Space then E to open the file explorer, or run `:Lazy` to see the plugin list. Starting Neovim with a filename opens that file directly.

If some icons appear as squares, choose a Nerd Font in your terminal profile.

If Neovim reports that `:Lazy` is unknown, run `:echo stdpath('config')` to see the configuration directory it is using. That path should match the one printed at the end of the install. When using a custom `NVIM_APPNAME` or `XDG_CONFIG_HOME`, use the same value for installation and launch.

### Why system packages are needed

| Dependency | What uses it |
| --- | --- |
| Git and curl | Git clones LazyVim and its plugins. curl downloads tools, parsers and formatters over HTTPS. |
| C compiler, make and Tree-sitter CLI | Tree-sitter builds native parser libraries for syntax highlighting, indentation and text objects. |
| ripgrep | LazyVim's picker searches file contents. |
| xclip | Neovim uses this for the clipboard under X11 or WSLg. Other providers include `wl-clipboard` on Wayland and `win32yank.exe` on WSL without WSLg. |
| tar, gzip, unzip, coreutils and diffutils | The installer and plugins extract downloads, check checksums, and compare the new configuration with the existing one. |

The installer checks for missing commands before requesting system packages. Your package manager may ask for `sudo`. Automatic package installation recognizes Ubuntu/Debian, Fedora, openSUSE, Arch and Alpine. The downloadable Neovim binaries target glibc-based Linux. Alpine uses its native packages and needs a repository that provides Neovim 0.12 or newer and the Tree-sitter CLI.

LazyVim setup has been tested on x86-64 with Ubuntu 24.04 and 26.04 on WSL, Debian 13, and Alpine 3.24.

## Set up the WSL profile in Windows Terminal

Open Windows Terminal 1.24 or newer, then open your distribution directly from its profile menu. From that Bash tab, run:

```bash
bash install-wsl-profile.sh --dry-run
bash install-wsl-profile.sh
```

The preview shows which settings file and distribution the installer will use. The installer sets OneDark, acrylic, 90% opacity and a bar cursor for the selected WSL profile. It also applies global Windows Terminal shortcuts and copy settings, and adds a Bash prompt hook so duplicated panes can inherit the current directory. It prints the settings backup path when it writes changes. Install Python 3 if the preview reports it is missing. The installer uses it to read Windows Terminal's JSON with comments and merge the settings.

When the active profile identifies a single settings file, the installer picks it automatically. Otherwise it labels the choices as packaged stable, Preview, Canary or standalone. In the same Windows Terminal window, open **Settings → Open JSON file**, check the path shown by your editor, and select the matching entry. A path under `Packages/Microsoft.WindowsTerminal_…/LocalState` belongs to the packaged stable app. A path under `LocalAppData/Microsoft/Windows Terminal` belongs to the standalone app. Press Enter at the menu to cancel, or pass the exact settings path in WSL format:

```bash
bash install-wsl-profile.sh --settings "/mnt/c/path/to/settings.json"
```

## Update Neovim

From the checkout, run:

```bash
bash install-lazyvim.sh --update-neovim
```

This checks the latest stable upstream release and verifies the download before installing a newer build under `~/.local`. It needs Python 3, curl and the standard archive tools. If you use a system package manager to maintain Neovim, you can update through that manager instead. On Alpine, use `apk upgrade neovim`. Open a new Bash session after updating and run `nvim --version` to check which version is active. Your LazyVim configuration and pinned plugins stay as they are.
