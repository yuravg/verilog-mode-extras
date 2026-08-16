# verilog-mode-extras
Small Emacs Lisp extras for verilog-mode.

Each file is standalone: it has its own symbol prefix, its own `provide`, and
depends on no other file here. Load only the ones you want.

## Install

Clone the repository and add it to `load-path`:

```elisp
(add-to-list 'load-path "/path/to/verilog-mode-extras")
```

With `use-package`, the package name is the feature - the file's own name,
not the minor mode's function name (which ends in `-mode`):

```elisp
(use-package verilog-highlight-begin-end
  :load-path "/path/to/verilog-mode-extras"
  :config
  (verilog-highlight-begin-end-global-mode 1))
```

## Extras

### verilog-highlight-begin-end

Highlights the region between a matching pair of block keywords when point is at
either keyword, the way `show-paren-mode` does for literal parens. Two pairs are
covered:

| Opening | Closing |
|---------|---------|
| `begin` | `end` |
| `fork`  | `join`, `join_any`, `join_none` |

Each pair is matched on its own, so a `fork` block nested in a `begin` block
(or the reverse) highlights correctly. The file keeps its `begin`/`end` name,
and with it its symbol prefix, now that it covers `fork`/`join` too.

Loading the file enables nothing by itself. Turn the mode on per buffer with
`M-x verilog-highlight-begin-end-mode`, or in every Verilog buffer:

```elisp
(require 'verilog-highlight-begin-end)
(verilog-highlight-begin-end-global-mode 1)
```

Customize the group `verilog-highlight-begin-end` to choose whether the whole
block or only the two keywords is highlighted
(`verilog-highlight-begin-end-style`), to change how far the search for a
partner keyword runs (`verilog-highlight-begin-end-max-distance`), or to restyle
the face (`verilog-highlight-begin-end-face`).
