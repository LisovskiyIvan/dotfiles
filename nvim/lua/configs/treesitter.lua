local M = {}

M.install_dir = vim.fn.stdpath "data" .. "/site"

M.languages = {
  "vim",
  "lua",
  "vimdoc",
  "html",
  "css",
  "c",
  "cpp",
  "go",
  "rust",
  "zig",
  "javascript",
  "typescript",
  "tsx",
  "jsx",
  "python",
  "gdscript",
  "godot_resource",
  "gleam",
  "odin",
  "c3",
  "v",
  "glsl",
  "goose",
  "blood",
}

-- Goose и Blood не входят в nvim-treesitter: грамматики живут в репо компиляторов/зеркалах.
local custom_parsers = {
  goose = {
    install_info = {
      url = "https://github.com/aardappel/goose",
      revision = "6a4acbf24437950c4b6351f7839840149f2415c6",
      location = "tree-sitter",
      generate = true,
      generate_from_json = false,
    },
    tier = 2,
  },
  blood = {
    install_info = {
      url = "https://github.com/anomalyco/tree-sitter-blood",
      revision = "53868306130cb4039580b2d12bf9d57684f93ab8",
      queries = "queries",
    },
    tier = 2,
  },
}

function M.opts()
  return {
    install_dir = M.install_dir,
    -- Also read by NvChad's :TSInstallAll user command.
    ensure_installed = M.languages,
  }
end

function M.setup(opts)
  local ts = require "nvim-treesitter"

  vim.api.nvim_create_autocmd("User", {
    group = vim.api.nvim_create_augroup("ConfigTreesitterParsers", { clear = true }),
    pattern = "TSUpdate",
    callback = function()
      local parsers = require "nvim-treesitter.parsers"
      for name, parser in pairs(custom_parsers) do
        parsers[name] = parser
      end
    end,
  })

  ts.setup { install_dir = opts.install_dir or M.install_dir }
  ts.install(M.languages)

  pcall(dofile, vim.g.base46_cache .. "syntax")
  pcall(dofile, vim.g.base46_cache .. "treesitter")

  vim.api.nvim_create_autocmd("FileType", {
    group = vim.api.nvim_create_augroup("ConfigTreesitterIndent", { clear = true }),
    callback = function(args)
      local lang = vim.treesitter.language.get_lang(vim.bo[args.buf].filetype)
      if lang and vim.treesitter.query.get(lang, "indents") then
        vim.bo[args.buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
      end
    end,
  })
end

return M
