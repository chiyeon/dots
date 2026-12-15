# chiyeon/dots
a collection of... dots

`home/` holds common, system-agnostic scripts & configuration for \*NIX systems (macOS and any linux). it tries to stay up to date... it tries.

`hosts/<name>/home/` holds device specific configuration layered on top, e.g. `drpepper-t14s` (Thinkpad T14s Gen3, sway) and `twilight-t480s`. `hosts/<name>/extras/` has things that aren't dotfiles (fonts, wallpapers, system configs).

## Setup
Create symlinks of all `home/` dot files (backs up existing files)
```
./sync.sh
```

Add a host to also link its files; they override `home/` where both have the same file
```
./sync.sh drpepper-t14s
```

The host is remembered (in `~/.local/state/dots/host`), so later runs need no argument. Without a saved host, `sync.sh` uses the one named like `hostname -s` if it exists. Switching hosts removes the old host's links (only links that point into this repo are ever removed). `--no-host` goes back to common files only, `--prune` cleans up stale links without a switch, and `-n` shows what would happen. Failures are listed and make the script exit non-zero. Works with macOS's bash 3.2.

Alternatively `./sync.sh --help`

### Default apps
After syncing, set default apps (vim in a terminal for text, imv for images, vlc for audio/video):
```
mime-defaults
```
The terminal comes from `$TERMINAL` (defaults to foot, then kitty).

### Preview
macOS quick look style previews (mpv, imv, bat, zathura) in a floating sway window (sway rules live in the `drpepper-t14s` host). `preview <file>` toggles it (or switches to another file), as does space in thunar.
```
sudo pacman -S --needed mpv imv bat zathura zathura-pdf-mupdf
thunar-preview
```

### Local overrides
Machine-specific settings go in `~/.zshenv.local`, `~/.zprofile.local`, `~/.zshrc.local` and `~/.config/tmux/tmux.local.conf` (all untracked, sourced if present).

### Nested tmux
A tmux started from an ssh session uses `C-a` as its prefix and a light status bar at the bottom; the local one keeps `C-b` and its bar at the top. F12 turns the local tmux "off" so every key (Alt-hjkl, shift-arrows...) reaches the inner one; F12 again turns it back on.

### Secrets
`hosts/*/home/.config/waybar/modules/mail.py` reads its IMAP login from `~/.config/waybar/mailsecrets.py` (`username`, `password`, `server`), which stays outside the repo.

### vim plugins
vim plugins are on by default; vim-plug and the plugins download on the first run. To turn them off for a machine:
```
echo 'export VIM_ENABLE_PLUGINS=0' >> ~/.zshenv.local
```

### Migrating from the old layout
vim and tmux configs now live under `~/.config`. On existing machines delete an old `~/.tmux.conf` (tmux reads it before `~/.config/tmux/tmux.conf`). `~/.vimrc` is now a small shim that sync links for you; it loads `~/.config/vim/vimrc`, so a leftover real `~/.vimrc` just gets backed up to `~/.vimrc.bak`.
