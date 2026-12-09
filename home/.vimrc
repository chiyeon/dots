" Vim < 9.1.0327 (e.g. Debian 12's 9.0) doesn't look in ~/.config/vim,
" so load the real config from there. Newer Vim reads ~/.vimrc first too.
let s:xdg = (empty($XDG_CONFIG_HOME) ? expand('~/.config') : $XDG_CONFIG_HOME) . '/vim/vimrc'
if filereadable(s:xdg)
  let $MYVIMRC = s:xdg
  execute 'source ' . fnameescape(s:xdg)
endif
