# nvim config

NvChad v2.5 + lazy.nvim. Нужен **Neovim >= 0.12** (используются `:restart`,
`vim.opt.autocomplete`, `vim.lsp.config`/`vim.lsp.enable`).

```sh
git clone <this repo> ~/.config/nvim
nvim   # lazy.nvim сам поставит плагины
```

## Ставится автоматически через Mason

Mason (`mason-lspconfig` + `mason-tool-installer`) при первом запуске ставит:

- LSP: `rust_analyzer`, `pyright`, `clangd`, `zls`, `oxlint`, `ols`, `c3_lsp`
- форматтеры: `stylua`, `clang_format`

Для диагностики `c3_lsp` нужен компилятор `c3c` в `PATH` (сейчас `/usr/bin/c3c`,
stdlib в `/usr/lib/c3c/lib/std`).

## Поставить вручную (вне nvim, Mason этого не умеет)

### Обязательное

- **tsrs** — TypeScript/JavaScript LSP вместо `tsgo`/`ts_ls`/`vtsls`
  (все три намеренно выключены). Бинарь ищется в `PATH`, затем `~/.bun/bin/tsrs`.

  ```sh
  bun add -g tsrs
  ```

  Без бинаря TS/JS останутся без LSP — ошибки не будет, сервер просто не включится.

- **lazygit** — для `<leader>gg`, `lazygit.nvim`. `brew install lazygit`.

- **oxfmt** — форматтер JS/TS (conform). `brew install oxfmt` или `bun add -g oxfmt`.

- **black** — форматтер Python (conform). `uv tool install black` / `pipx install black`.
  Сейчас в `mason-tool-installer` его нет, поэтому без отдельной установки
  `python` молча не форматируется.

- **zig** — даёт `zigfmt` (conform). `brew install zig`.

### По языкам — только если язык нужен

- **blood** — компилятор Blood (https://github.com/anomalyco/blood) в `PATH`
  (сейчас `~/.local/bin/blood`). LSP = `blood lsp`; синтаксис — tree-sitter
  парсер `blood` из `anomalyco/tree-sitter-blood` (revision закреплён в
  `lua/configs/treesitter.lua`, queries ставятся вместе с парсером).
- **goose** — компилятор Goose (https://github.com/aardappel/goose) в `PATH`
  (сейчас `~/.local/bin/goose`). LSP = `goose lsp`; синтаксис — tree-sitter
  парсер `goose`, nvim-treesitter сам скачает его из репо компилятора
  (revision закреплён в `lua/configs/treesitter.lua`), queries лежат в `queries/goose/`.
- **gleam** — `brew install gleam`; LSP = `gleam lsp`, форматтер = `gleam format --stdin` (conform).
- **ols** — Odin language server. Ставится Mason'ом, но сам компилятор Odin — отдельно.
- **Godot** — `gdscript` LSP не запускает процесс, а коннектится к `127.0.0.1:6005`.
  Нужен открытый редактор Godot 4 с включённым LSP (Editor Settings → Network → Language Server).
- **V** — `v-analyzer` ставится вручную и пропатчен (в Mason закомментирован,
  чтобы не перезаписался). В конфиге жёстко прописаны Linux-пути
  `/usr/lib/vlang` и `/usr/bin/v` — на macOS их надо править.
- **vue_ls** — нужен `typescript-language-server` в Mason (в `ensure_installed` его нет,
  но `tsdk` для `vue_ls` указывает в `~/.local/share/nvim/mason/packages/typescript-language-server`):

  ```vim
  :MasonInstall typescript-language-server
  ```

- **Luau / Roblox / Rojo** — удалены из конфига. Ничего ставить не нужно.

### Медиа (опционально)

- **image.nvim** (markdown-картинки): ImageMagick + luarocks
  (`brew install imagemagick luarocks`).
- **img-clip.nvim** (вставка картинки из буфера в markdown): macOS — `brew install pngpaste`;
  Wayland — `wl-clipboard`.
- **fff.nvim** при сборке скачивает готовый бинарь, fallback — `cargo build`.
- **ripgrep** — нужен telescope (NvChad) и удобен остальному; `brew install ripgrep`.

## Что ещё лишнее (кандидаты на удаление)

- `lua/config/remote_clipboard.lua` — модуль нигде не подключается (`require` отсутствует).
- `queries/vim/highlights.scm` — 361 строка вендорных queries для vim-парсера,
  перекрывают runtime-версию и давно не обновлялись.
- `snippets/typescript.json.bak` — бэкап-файл.
- Мёртвый код: закомментированный блок `vtsls` в конце `lua/configs/lspconfig.lua`,
  `-- test new blink`, закомментированные `m`/`M` в `lua/mappings.lua`.
- `go.nvim` с `lsp_cfg = true` — второй конфиг поверх `gopls` из `lspconfig.lua`
  (двойные настройки/диагностики).
- `codediff.nvim` объявлен дважды: отдельным spec и зависимостью Neogit.
- `telescope.nvim` в зависимостях Neogit — NvChad уже подключает telescope.
- `image.nvim` с `rocks.hererocks = true` — тяжёлая сборка Lua-роков ради картинок.
- `stylua` в `conform.lua` жёстко указывает на `mason/bin/stylua`; если stylua
  поставлен через brew/cargo, форматирование Lua сломается.

# Credits

1. Lazyvim starter https://github.com/LazyVim/starter — NvChad starter вдохновлён им.
