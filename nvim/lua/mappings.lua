require "nvchad.mappings"

-- add yours here

local map = vim.keymap.set

-- Ctrl-H/J/K/L: move between Neovim splits; at the edge move to Herdr panes/tabs.
local function herdr_step(direction)
  local nav = vim.fn.exepath "nvim-nav"
  if nav == "" then
    local fallback = vim.fn.expand "~/.local/bin/nvim-nav"
    if vim.fn.executable(fallback) == 1 then
      nav = fallback
    end
  end
  if nav == "" then
    return
  end
  pcall(vim.system, { nav, "edge", direction }, { detach = true })
end

local function navigate_window_or_edge(wincmd, direction)
  local current = vim.api.nvim_get_current_win()
  pcall(vim.cmd, "wincmd " .. wincmd)
  if vim.api.nvim_get_current_win() == current then
    herdr_step(direction)
  end
end

map("n", "<C-h>", function()
  navigate_window_or_edge("h", "left")
end, { desc = "Window left / Herdr pane, tab edge" })
map("n", "<C-j>", function()
  navigate_window_or_edge("j", "down")
end, { desc = "Window down / Herdr pane, workspace edge" })
map("n", "<C-k>", function()
  navigate_window_or_edge("k", "up")
end, { desc = "Window up / Herdr pane, workspace edge" })
map("n", "<C-l>", function()
  navigate_window_or_edge("l", "right")
end, { desc = "Window right / Herdr pane, tab edge" })

-- Override NvChad <A-h> (conflicts with Hyprland Alt+H) -> <A-o>
map({ "n", "t" }, "<A-h>", "<nop>", { desc = "disabled (conflicts with Hyprland)" })
map({ "n", "t" }, "<A-o>", function()
  require("nvchad.term").toggle { pos = "sp", id = "htoggleTerm" }
end, { desc = "terminal toggleable horizontal term" })

local function jump_to_first_definition(opts)
  local item = opts.items[1]
  if not item then
    return
  end

  if item.bufnr and item.bufnr > 0 then
    vim.api.nvim_set_current_buf(item.bufnr)
  elseif item.filename then
    vim.cmd(("edit %s"):format(vim.fn.fnameescape(item.filename)))
  end

  vim.api.nvim_win_set_cursor(0, { item.lnum, math.max(item.col - 1, 0) })
end

-- Escape
map("n", ";", ":", { desc = "CMD enter command mode" })
map("i", "jk", "<ESC>")
map("i", "jj", "<ESC>")

-- Buffer (NvChad already has <leader>x for close)
map("n", "<leader>bo", function()
  local cur = vim.api.nvim_get_current_buf()
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if buf ~= cur and vim.api.nvim_buf_is_valid(buf) and vim.bo[buf].buflisted then
      vim.api.nvim_buf_delete(buf, { force = true })
    end
  end
end, { desc = "Close other buffers" })
map("n", "H", "<cmd>bp<cr>", { desc = "Previous buffer" })
map("n", "L", "<cmd>bn<cr>", { desc = "Next buffer" })

-- LSP
map("n", "gd", function()
  vim.lsp.buf.definition { on_list = jump_to_first_definition }
end, { desc = "LSP go to definition" })
map("n", "gr", vim.lsp.buf.references, { desc = "LSP references" })
map("n", "<leader>ca", vim.lsp.buf.code_action, { desc = "Code action" })
map("n", "<leader>.", vim.lsp.buf.code_action, { desc = "Code action" })
map("n", "<leader>ti", function()
  vim.lsp.inlay_hint.enable(not vim.lsp.inlay_hint.is_enabled())
end, { desc = "Toggle inlay hints" })

-- Git
map("n", "<leader>gg", "<cmd>LazyGit<cr>", { desc = "LazyGit" })
map("n", "<leader>ghd", function()
  require("gitsigns").toggle_signs()
end, { desc = "Toggle diff hunks" })
map("n", "]h", function()
  if vim.wo.diff then vim.cmd("normal! ]c") else require("gitsigns").next_hunk() end
end, { desc = "Next hunk" })
map("n", "[h", function()
  if vim.wo.diff then vim.cmd("normal! [c") else require("gitsigns").prev_hunk() end
end, { desc = "Prev hunk" })
map("n", "<leader>gb", function()
  require("gitsigns").toggle_current_line_blame()
end, { desc = "Toggle git blame inline" })
map("n", "<leader>gB", function()
  require("gitsigns").blame_line { full = true }
end, { desc = "Git blame (full)" })

-- UI
map("n", "<leader>uw", function()
  vim.wo.wrap = not vim.wo.wrap
end, { desc = "Toggle soft wrap" })
map("n", "<leader>um", "<cmd>RenderMarkdown toggle<cr>", { desc = "Toggle markdown render" })

-- Search
map("n", "<leader>s", function()
  vim.fn.feedkeys("/" .. vim.fn.expand("<cword>"), "n")
end, { desc = "Search word under cursor" })

-- Override NvChad telescope keymaps with fff/native
map("n", "<leader>ff", "<cmd>FFFFind<cr>", { desc = "Find files" })
map("n", "<leader>fa", "<cmd>FFFFind<cr>", { desc = "Find all files" })
map("n", "<leader>fw", "<cmd>FFFFind<cr>", { desc = "Live grep" })
map("n", "<leader>fb", "<cmd>buffers<cr>", { desc = "Find buffers" })
map("n", "<leader>cm", "<cmd>LazyGit<cr>", { desc = "Git commits" })
map("n", "<leader>gt", "<cmd>LazyGit<cr>", { desc = "Git status" })

-- Line movement
map("n", "J", ":m .+1<cr>==", { desc = "Move line down" })
map("n", "K", ":m .-2<cr>==", { desc = "Move line up" })

-- Quickfix
map("n", "<leader>q", function()
  vim.cmd("cclose")
  vim.cmd("lclose")
end, { desc = "Close quickfix & loclist" })


-- Multi-cursor: select next/prev occurrence (visual mode) — like Zed editor::SelectNext
local function visual_select_next()
  vim.cmd('normal! y')
  vim.fn['vm#commands#find_under'](1, 0)
  vim.fn['vm#commands#find_next'](0, 0)
end
local function visual_select_prev()
  vim.cmd('normal! y')
  vim.fn['vm#commands#find_under'](1, 0)
  vim.fn['vm#commands#find_prev'](0, 0)
end
map("x", "n", visual_select_next, { desc = "Select next occurrence" })
map("x", "N", visual_select_prev, { desc = "Select previous occurrence" })
-- Normal mode: m/M also add occurrences when VM is active (passthrough otherwise)
-- map("n", "m", function()
--   if vim.fn.exists('b:VM_Selection') == 1 then
--     return '<Cmd>call vm#commands#find_next(0, 0)<CR>'
--   else
--     return 'm'
--   end
-- end, { expr = true, remap = false, desc = "VM: select next" })
-- map("n", "M", function()
--   if vim.fn.exists('b:VM_Selection') == 1 then
--     return '<Cmd>call vm#commands#find_prev(0, 0)<CR>'
--   else
--     return 'M'
--   end
-- end, { expr = true, remap = false, desc = "VM: select previous" })
--
-- hover
map("n", "<leader>h", "<nop>", { desc = "disable neochad s" })
map("n", "<leader>h", vim.lsp.buf.hover, { desc = "LSP hover" })
local function builtin_rename()
  vim.lsp.buf.rename(nil, {})
end
map("n", "<leader>rn", builtin_rename, { desc = "LSP rename" })
map("n", "<leader>ra", builtin_rename, { desc = "LSP rename" })
