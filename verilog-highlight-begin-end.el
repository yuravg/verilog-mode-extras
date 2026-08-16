;;; verilog-highlight-begin-end.el --- Highlight matching begin/end in verilog-mode -*- lexical-binding: t; -*-

;; Author: Yuriy VG <yuravg@gmail.com>
;; Version: 1.1.0
;; URL: https://github.com/yuravg/verilog-mode-extras
;; Keywords: languages, tools
;; Package-Requires: ((emacs "29.1"))

;;; Commentary:

;; Analogous to `show-paren-mode', but for Verilog's block keyword
;; pairs instead of literal parens/brackets:
;;
;;     begin ... end
;;     fork  ... join / join_any / join_none
;;
;; When point sits right before an opening keyword or right after a
;; closing one, the whole enclosed block gets highlighted with an
;; overlay.  The file keeps its begin/end name, and with it its symbol
;; prefix, now that it covers fork/join too.
;;
;; Loading this file enables nothing on its own.  Turn the mode on per
;; buffer with M-x verilog-highlight-begin-end-mode, or in every
;; Verilog buffer from your init file:
;;
;;     (verilog-highlight-begin-end-global-mode 1)
;;
;; The equivalent hook form works too:
;;
;;     (add-hook 'verilog-mode-hook #'verilog-highlight-begin-end-mode)

;;; Code:

;;;; Customization

(defgroup verilog-highlight-begin-end nil
  "Highlight matching Verilog block keyword pairs.
Covers `begin'/`end' and `fork'/`join'."
  :group 'languages
  :prefix "verilog-highlight-begin-end-")

(defcustom verilog-highlight-begin-end-style 'expression
  "How to highlight a matching Verilog block keyword pair.
The value `expression' highlights the whole block between the two
keywords.  The value `keywords' highlights only the keywords
themselves, leaving the block body untouched.  These mirror the
like-named values of `show-paren-style'."
  :type '(choice (const :tag "Whole block between the keywords" expression)
                 (const :tag "The begin/end keywords only" keywords))
  :group 'verilog-highlight-begin-end)

(defcustom verilog-highlight-begin-end-max-distance 102400
  "How far to search for the partner of a block keyword.
The value is a character distance from the starting keyword.  The
search gives up there, so a keyword whose partner is far away, or
which has no partner at all, costs a bounded amount of work rather
than a scan to the end of the buffer.  Lower it if editing feels
sluggish in very large files.  A nil value searches without any
limit.  The default matches `blink-matching-paren-distance'."
  :type '(choice (const :tag "No limit" nil)
                 (integer :tag "Maximum distance in characters"))
  :group 'verilog-highlight-begin-end)

;;;; Faces

(defface verilog-highlight-begin-end-face
  '((t :inherit show-paren-match))
  "Face used to highlight a matching Verilog block keyword pair."
  :group 'verilog-highlight-begin-end)

;;;; Constants

(defconst verilog-highlight-begin-end--block-delimiters
  '(("\\_<begin\\_>" . "\\_<end\\_>")
    ("\\_<fork\\_>"  . "\\_<join\\(?:_any\\|_none\\)?\\_>"))
  "Verilog block keyword pairs, as OPENER-REGEXP . CLOSER-REGEXP conses.
Each pair is scanned on its own, counting only its own two
keywords.  That is what makes a `fork' block inside a `begin'
block, or the reverse, match correctly: neither scan ever sees the
other pair's keywords, and Verilog blocks nest properly.

The symbol boundaries carry the weight in both entries.  They keep
the rest of the `end...' keyword family (`endmodule', `endcase',
`endfunction', ...) and identifiers such as `end_of_frame' out of
the `end' match, and they stop `join' from matching the first four
characters of `join_any' or `join_none'.")

(defconst verilog-highlight-begin-end--overlay-property
  'verilog-highlight-begin-end
  "Property marking every overlay this mode puts in a buffer.
It is what lets `verilog-highlight-begin-end--sweep-buffer' find
overlays that are no longer on
`verilog-highlight-begin-end--overlays'.")

;;;; Overlays

(defvar verilog-highlight-begin-end--overlays nil
  "Overlays currently highlighting a block keyword pair, in any buffer.
Deliberately global rather than buffer-local, for two reasons.
The overlays must stay deletable from whichever buffer the next
command happens to run in, since that is how the highlight gets
cleared when point leaves the Verilog buffer.  And a buffer-local
list is silently reset to nil by `kill-all-local-variables' - a
major-mode change, `normal-mode', `revert-buffer' - which would
strand the very overlays it was the only record of.

The `keywords' value of `verilog-highlight-begin-end-style' needs
two overlays, one per keyword, so this is a list rather than a
single overlay.")

(defun verilog-highlight-begin-end--highlight (start end)
  "Highlight the region from START to END in the current buffer."
  (let ((overlay (make-overlay start end)))
    (overlay-put overlay verilog-highlight-begin-end--overlay-property t)
    (overlay-put overlay 'face 'verilog-highlight-begin-end-face)
    (push overlay verilog-highlight-begin-end--overlays)))

(defun verilog-highlight-begin-end--unhighlight ()
  "Delete every overlay currently highlighting a block keyword pair.
Safe to call from any buffer, and safe to call twice: deleting an
already deleted overlay does nothing."
  (mapc #'delete-overlay verilog-highlight-begin-end--overlays)
  (setq verilog-highlight-begin-end--overlays nil))

(defun verilog-highlight-begin-end--sweep-buffer ()
  "Delete every overlay of this mode found in the current buffer.
This is the recovery path for overlays that are no longer on
`verilog-highlight-begin-end--overlays' and so can no longer be
deleted by position-independent means.  It walks the whole buffer,
so it runs only when the mode is switched on or off, never from a
command hook."
  (save-restriction
    (widen)
    (remove-overlays (point-min) (point-max)
                     verilog-highlight-begin-end--overlay-property t)))

;;;; Keyword scanning

(defun verilog-highlight-begin-end--in-comment-or-string-p (position)
  "Return non-nil when POSITION lies inside a comment or a string.
`syntax-ppss' leaves point where it parsed to, which would make a
caller's `re-search-forward' loop find the same match forever, so
point is restored here rather than at each call site."
  (save-excursion
    (nth 8 (syntax-ppss position))))

(defun verilog-highlight-begin-end--search-bound (start dir)
  "Return the position to stop searching at, from START along DIR.
Return nil when `verilog-highlight-begin-end-max-distance' asks
for an unlimited search, which is what the search functions expect
as their unbounded BOUND argument."
  (let ((distance verilog-highlight-begin-end-max-distance))
    (when distance
      (if (> dir 0)
          (min (point-max) (+ start distance))
        (max (point-min) (- start distance))))))

(defun verilog-highlight-begin-end--delimiter-regexp (delimiters)
  "Return a regexp matching either keyword of DELIMITERS.
DELIMITERS is one entry of
`verilog-highlight-begin-end--block-delimiters'.  Group 1 of the
result matches its opening keyword and group 2 its closing one, so
a scan can tell which of the two it just stepped over."
  (concat "\\(?1:" (car delimiters) "\\)\\|\\(?2:" (cdr delimiters) "\\)"))

(defun verilog-highlight-begin-end--scan (start dir delimiters)
  "Find the block keyword matching the one point started at.
Scan from START in direction DIR, 1 for forward or -1 for
backward, for the partner of DELIMITERS, one entry of
`verilog-highlight-begin-end--block-delimiters'.  Keywords inside
comments and string literals are ignored, so a commented-out
`begin' does not shift the match.  Give up after
`verilog-highlight-begin-end-max-distance' characters.  Return the
bounds of the matching keyword as a cons cell of buffer positions,
or nil if no match was found."
  (save-excursion
    (goto-char start)
    (let ((depth 1)
          (case-fold-search nil)
          ;; Going forward it is the opening keyword that nests one level
          ;; deeper; going backward, the closing one.
          (deepening-group (if (> dir 0) 1 2))
          (regexp (verilog-highlight-begin-end--delimiter-regexp delimiters))
          (bound (verilog-highlight-begin-end--search-bound start dir)))
      (catch 'found
        (while (if (> dir 0)
                   (re-search-forward regexp bound t)
                 (re-search-backward regexp bound t))
          ;; Read the match before `syntax-ppss', which may clobber match data.
          (let ((deepens (match-beginning deepening-group))
                (bounds (cons (match-beginning 0) (match-end 0))))
            (unless (verilog-highlight-begin-end--in-comment-or-string-p
                     (car bounds))
              (if deepens
                  (setq depth (1+ depth))
                (setq depth (1- depth))
                (when (zerop depth)
                  (throw 'found bounds))))))
        nil))))

(defun verilog-highlight-begin-end--pair-for-delimiters (delimiters)
  "Return the DELIMITERS block point is sitting at, or nil.
DELIMITERS is one entry of
`verilog-highlight-begin-end--block-delimiters'.  The value has the
shape `verilog-highlight-begin-end--pair-at-point' describes."
  (let ((case-fold-search nil)
        (opener (car delimiters))
        (closer (cdr delimiters)))
    (cond
     ;; Point is right before the opening keyword -> look forward for its
     ;; partner.
     ((looking-at opener)
      ;; Read the match before `syntax-ppss', which may clobber match data.
      (let ((opening (cons (match-beginning 0) (match-end 0))))
        (unless (verilog-highlight-begin-end--in-comment-or-string-p
                 (car opening))
          (let ((closing (verilog-highlight-begin-end--scan
                          (cdr opening) 1 delimiters)))
            (when closing
              (list (car opening) (cdr opening) (car closing) (cdr closing)))))))
     ;; Point is right after the closing keyword -> look backward for its
     ;; partner.  Limiting the look-back to the current line is deliberate,
     ;; not a shortcut: no keyword spans a line break, so nothing on an
     ;; earlier line can be the keyword point sits immediately after.  Point
     ;; at column 0 of the line following an "end" therefore highlights
     ;; nothing, matching how `show-paren-mode' ignores a close paren left
     ;; on the previous line.
     ((looking-back closer (line-beginning-position))
      (let ((closing (cons (match-beginning 0) (match-end 0))))
        (unless (verilog-highlight-begin-end--in-comment-or-string-p
                 (car closing))
          (let ((opening (verilog-highlight-begin-end--scan
                          (car closing) -1 delimiters)))
            (when opening
              (list (car opening) (cdr opening)
                    (car closing) (cdr closing))))))))))

(defun verilog-highlight-begin-end--pair-at-point ()
  "Return the block keyword pair point is sitting at, or nil.
The pair is returned as the list
\(OPEN-START OPEN-END CLOSE-START CLOSE-END) of buffer positions.
Point qualifies right before an opening keyword (`begin', `fork')
or right after a closing one (`end', `join', `join_any',
`join_none'), the two spots at which `show-paren-mode' reacts to a
paren.  Nil means point is not at a keyword, the keyword is
commented out or inside a string, or its partner was not found.

Only one entry of `verilog-highlight-begin-end--block-delimiters'
can match at a given point, since no keyword belongs to two of
them, so the first pair found is the answer."
  (catch 'found
    (dolist (delimiters verilog-highlight-begin-end--block-delimiters)
      (let ((pair (verilog-highlight-begin-end--pair-for-delimiters delimiters)))
        (when pair
          (throw 'found pair))))
    nil))

;;;; Highlight update

(defun verilog-highlight-begin-end--update ()
  "Highlight the block keyword pair at point, clearing any previous one.
Highlights according to `verilog-highlight-begin-end-style', the
way `show-paren-mode' does for literal parens."
  (verilog-highlight-begin-end--unhighlight)
  (pcase (verilog-highlight-begin-end--pair-at-point)
    (`(,open-start ,open-end ,close-start ,close-end)
     (if (eq verilog-highlight-begin-end-style 'keywords)
         (progn
           (verilog-highlight-begin-end--highlight open-start open-end)
           (verilog-highlight-begin-end--highlight close-start close-end))
       ;; An empty block has nothing between the keywords to highlight.
       (when (< open-end close-start)
         (verilog-highlight-begin-end--highlight open-end close-start))))))

;;;; Mode definition

;;;###autoload
(define-minor-mode verilog-highlight-begin-end-mode
  "Highlight the region between matching Verilog block keywords.
Covers `begin' ... `end' and `fork' ... `join'/`join_any'/`join_none'.
Works the same way `show-paren-mode' highlights the contents of
parens: with point right before an opening keyword or right after a
closing one, the pair is located and highlighted according to
`verilog-highlight-begin-end-style'."
  :lighter nil
  ;; Both directions start from a clean buffer: the sweep also reclaims
  ;; overlays orphaned by a `kill-all-local-variables' since the last run.
  (verilog-highlight-begin-end--unhighlight)
  (verilog-highlight-begin-end--sweep-buffer)
  (if verilog-highlight-begin-end-mode
      (add-hook 'post-command-hook #'verilog-highlight-begin-end--post-command)
    (unless (verilog-highlight-begin-end--enabled-anywhere-p)
      (remove-hook 'post-command-hook
                   #'verilog-highlight-begin-end--post-command))))

;;;; Command hook
;;
;; These two follow the mode definition because they read the mode
;; variable, which `define-minor-mode' creates.

(defun verilog-highlight-begin-end--post-command ()
  "Refresh the block keyword highlight after every command.
This runs from the global value of `post-command-hook', in every
buffer, and always clears the old highlight before deciding
whether to draw a new one.  A buffer-local hook would not do: it
never runs after a command that leaves the Verilog buffer - a
`switch-to-buffer', a click in another window, anything that reads
from the minibuffer - so the pair stayed lit in a buffer point had
already left.

Errors are demoted because an error signalled from
`post-command-hook' makes Emacs drop the offending function from
the hook, which would freeze the current highlight in place and
stop all further updates for the rest of the session."
  (with-demoted-errors "verilog-highlight-begin-end: %S"
    (verilog-highlight-begin-end--unhighlight)
    (when verilog-highlight-begin-end-mode
      (verilog-highlight-begin-end--update))))

(defun verilog-highlight-begin-end--enabled-anywhere-p ()
  "Return non-nil when any live buffer has the mode turned on.
The global `post-command-hook' entry stays installed as long as
this holds."
  (catch 'found
    (dolist (buffer (buffer-list))
      (when (buffer-local-value 'verilog-highlight-begin-end-mode buffer)
        (throw 'found t)))
    nil))

;;;; Global mode

(defun verilog-highlight-begin-end--turn-on ()
  "Enable `verilog-highlight-begin-end-mode' in a Verilog buffer.
Buffers in any other major mode are left alone.  This is the
turn-on function of `verilog-highlight-begin-end-global-mode'."
  (when (derived-mode-p 'verilog-mode)
    (verilog-highlight-begin-end-mode 1)))

;;;###autoload
(define-globalized-minor-mode verilog-highlight-begin-end-global-mode
  verilog-highlight-begin-end-mode
  verilog-highlight-begin-end--turn-on
  :group 'verilog-highlight-begin-end)

(provide 'verilog-highlight-begin-end)
;;; verilog-highlight-begin-end.el ends here
