-- Keep only your personal keybinding overrides here. Add new bindings or
-- unbind defaults before replacing them.

-- See current bindings and descriptions:
--   omarchy menu keybindings --print

-- To disable every Omarchy default binding, set this in
-- ~/.config/hypr/hyprland.lua before require("default.hypr.omarchy"), then add
-- only the bindings you want below:
--   omarchy_default_bindings = false

-- To disable all preinstalled app/webapp bindings, set:
--   omarchy_preinstalled_bindings = false

-- Add a new binding.
-- o.bind("SUPER + SHIFT + R", "SSH", "alacritty -e ssh your-server")

-- Window focus navigation with HJKL.
o.bind("ALT + H", "Focus on left window", hl.dsp.focus({ direction = "l" }))
o.bind("ALT + J", "Focus on below window", hl.dsp.focus({ direction = "d" }))
o.bind("ALT + K", "Focus on above window", hl.dsp.focus({ direction = "u" }))
o.bind("ALT + L", "Focus on right window", hl.dsp.focus({ direction = "r" }))
o.bind("SUPER + H", "Focus on left window", hl.dsp.focus({ direction = "l" }))

-- Change an existing binding by unbinding it first, then binding the key again.
-- This example changes SUPER+SPACE from the launcher to the Omarchy root menu.
-- hl.unbind("SUPER + SPACE")
-- o.bind("SUPER + SPACE", "Omarchy menu", "omarchy-menu toggle root")

-- Disable a default binding without replacing it.
-- hl.unbind("SUPER + SHIFT + B")

-- Split65 sends XF86Display from its consumer interface (keyd ignores that
-- interface, so it reaches Hyprland raw) on every USB connect. The default
-- bind cycles the workspace layout, so plugging the hub swapped tiling.
hl.unbind("XF86Display")

-- Logitech MX Keys examples:
-- o.bind("SUPER + SHIFT + S", nil, "omarchy-capture-screenshot")
-- o.bind("SUPER + H", nil, "voxtype record toggle")
-- o.bind("SUPER + PERIOD", nil, "omarchy-shell shell toggle omarchy.emojis")

-- Dictation: Hex instead of Superwhisper. Hex cannot grab a bare modifier on
-- Linux, so the desktop owns the keys.
o.bind_hold("ALT + Alt_R", "Start Hex dictation", "hex dictation start", "Stop Hex dictation", "~/.config/omarchy/bin/hex-dictate-stop", { ignore_mods = true })

-- Universal clipboard shortcuts with physical keycodes.
-- Hyprland resolves key names against the active layout, so "V" is not found
-- while a non-Latin layout (e.g. Russian) is active. Keycodes keep Super+C/V/X
-- working in every layout. Upstream: omarchy issue #7371.
local function send_key_once(mods, key)
  return function()
    hl.dispatch(hl.dsp.send_key_state({ mods = mods, key = key, state = "down" }))

    hl.timer(function()
      hl.dispatch(hl.dsp.send_key_state({ mods = mods, key = key, state = "up" }))
    end, { timeout = 50, type = "oneshot" })
  end
end

-- Terminal tag comes from default/hypr/apps/terminals.lua (dynamic tags have
-- a trailing "*").
local function active_window_is_terminal()
  local window = hl.get_active_window()
  if not window then
    return false
  end

  for _, tag in ipairs(window.tags or {}) do
    if tag:gsub("%*$", "") == "terminal" then
      return true
    end
  end

  return false
end

local function universal_clipboard_shortcut(default_mods, default_key, terminal_mods, terminal_key)
  return function()
    if active_window_is_terminal() then
      send_key_once(terminal_mods, terminal_key)()
    else
      send_key_once(default_mods, default_key)()
    end
  end
end

-- code:38 = A, code:54 = C, code:55 = V, code:53 = X.
o.rebind("SUPER + A", "Select all", send_key_once("CTRL", "code:38"))
o.rebind("SUPER + C", "Universal copy", universal_clipboard_shortcut("CTRL", "code:54", "CTRL SHIFT", "code:54"))
o.rebind("SUPER + V", "Universal paste", universal_clipboard_shortcut("CTRL", "code:55", "CTRL SHIFT", "code:55"))
o.rebind("SUPER + X", "Universal cut", send_key_once("CTRL", "code:53"))
