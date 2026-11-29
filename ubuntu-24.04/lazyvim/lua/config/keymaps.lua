-- Keymaps are automatically loaded on the VeryLazy event
-- Default keymaps that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/keymaps.lua
-- Add any additional keymaps here

-- Windows-style editing: clipboard, undo/redo, selection, and window cycling.
vim.cmd.runtime("scripts/mswin.vim")

-- mswin.vim only provides Ctrl+F in GUI builds; also enable it in the terminal.
vim.keymap.set("n", "<C-f>", "/", { desc = "Find in File" })
vim.keymap.set("i", "<C-f>", "<C-o>/", { desc = "Find in File" })
