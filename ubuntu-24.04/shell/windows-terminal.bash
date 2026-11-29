# Report the current directory so duplicated Windows Terminal panes inherit it.
[[ $- == *i* && -n ${WSL_DISTRO_NAME:-} ]] || return
_dotfiles_report_directory() {
    local previous=$? directory
    if directory=$(wslpath -w "$PWD"); then
        printf '\e]9;9;%s\e\\' "$directory"
    fi
    return "$previous"
}
# Bash executes each array entry, including an existing scalar at index zero.
for _dotfiles_hook in "${PROMPT_COMMAND[@]}"; do
    [[ $_dotfiles_hook == _dotfiles_report_directory ]] && break
done
[[ ${_dotfiles_hook:-} == _dotfiles_report_directory ]] || PROMPT_COMMAND+=(_dotfiles_report_directory)
unset _dotfiles_hook
