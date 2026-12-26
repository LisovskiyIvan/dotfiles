# keyd

`keyd` remaps keys at the evdev layer, before Hyprland/XKB sees them. Not auto-deployed by `apply.sh` because `/etc/keyd/` needs root.

## Setup (Arch / Omarchy)

```bash
sudo pacman -S keyd
sudo mkdir -p /etc/keyd
sudo ln -sfn "$HOME/dev/dotfiles/keyd/default.conf" /etc/keyd/default.conf
sudo systemctl enable --now keyd.service
sudo keyd reload  # apply config without restart
```

Check live events: `sudo keyd monitor`. Config errors: `sudo journalctl -eu keyd`.

## Current mapping (`default.conf`)

- `capslock` -> `leftcontrol`
- `leftcontrol` -> `leftmeta`
- `pageup` -> `grave`
- `pagedown` -> `print`

## Hyprland note

`hypr/input.lua` sets `kb_options = "compose:caps,..."`. With keyd active, Caps Lock never reaches XKB, so remove `compose:caps` (or map compose elsewhere) if you rely on it.
