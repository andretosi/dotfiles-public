-- Run inside the staged configuration after the blocking Lazy restore.
local function verify()
  assert(vim.v.errmsg == "", vim.v.errmsg)
  assert(vim.fn.exists(":Lazy") == 2, "The LazyVim configuration did not load")
  if vim.env.DOTFILES_EVERFOREST == "yes" then
    assert(vim.g.colors_name == "everforest", "Everforest did not load")
  end
  local lock = vim.json.decode(table.concat(vim.fn.readfile(vim.env.DOTFILES_LOCK), "\n"))
  local plugins = require("lazy.core.config").plugins
  for name, pin in pairs(lock) do
    local plugin = plugins[name]
    if name ~= "everforest" or vim.env.DOTFILES_EVERFOREST == "yes" then
      assert(plugin, "Missing plugin: " .. name)
      local head = vim.system({ "git", "-C", plugin.dir, "rev-parse", "HEAD" }, { text = true }):wait()
      assert(head.code == 0 and vim.trim(head.stdout) == pin.commit, "Unexpected revision: " .. name)
    end
  end

  local values = require("lazy.core.plugin").values
  local parser_opts = values(plugins["nvim-treesitter"], "opts", false)
  local languages = parser_opts.ensure_installed
  local formatters = values(plugins["mason.nvim"], "opts", false).ensure_installed
  -- Let the compiler finish writing each parser before Neovim opens it.
  parser_opts.ensure_installed = {}
  require("lazy").load({ plugins = { "nvim-treesitter", "mason.nvim" } })
  local installed = require("nvim-treesitter").install(languages, { summary = true }):wait(180000)
  assert(installed, "Could not install the required Tree-sitter parsers")
  local parser_dir = require("nvim-treesitter.config").get_install_dir("parser")
  for _, lang in ipairs(languages) do
    if not vim.treesitter.language.add(lang) then
      -- Neovim may have cached its runtime lookup before the parser directory existed.
      local loaded, err = vim.treesitter.language.add(lang, { path = vim.fs.joinpath(parser_dir, lang .. ".so") })
      assert(loaded, err)
    end
  end

  local registry = require("mason-registry")
  local missing = {}
  local ready = vim.wait(180000, function()
    missing = {}
    for _, formatter in ipairs(formatters) do
      if vim.fn.executable(formatter) ~= 1 or not registry.is_installed(formatter)
          or registry.get_package(formatter):is_installing() then
        table.insert(missing, "formatter:" .. formatter)
      end
    end
    return #missing == 0
  end, 250)
  assert(ready, "Timed out waiting for " .. table.concat(missing, ", "))
end

local ok, err = pcall(verify)
if not ok then
  io.stderr:write(tostring(err), "\n")
  vim.cmd("cquit 1")
end
