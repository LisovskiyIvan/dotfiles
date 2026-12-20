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
