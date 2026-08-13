;;; test-scan.el --- ERT tests for verilog-highlight-begin-end--scan -*- lexical-binding: t; -*-
;;; Commentary:

;; Tests exercise `verilog-highlight-begin-end--scan' and, for the one
;; case that is really about its caller,
;; `verilog-highlight-begin-end--update'.  Buffers get Verilog syntax
;; via `verilog-mode-syntax-table' directly rather than by calling
;; `verilog-mode', which hangs under `emacs --batch' here.

;;; Code:

(require 'ert)
(require 'verilog-mode)
(require 'verilog-highlight-begin-end)

(defmacro verilog-highlight-begin-end-tests--with-buffer (content &rest body)
  "Run BODY in a temp buffer holding CONTENT with Verilog syntax."
  (declare (indent 1))
  `(with-temp-buffer
     (set-syntax-table verilog-mode-syntax-table)
     (insert ,content)
     ,@body))

(defun verilog-highlight-begin-end-tests--pos-before (re &optional count)
  "Return the start of the COUNT'th (default 1) match of RE from point-min."
  (goto-char (point-min))
  (re-search-forward re nil nil (or count 1))
  (match-beginning 0))

(defun verilog-highlight-begin-end-tests--pos-after (re &optional count)
  "Return the end of the COUNT'th (default 1) match of RE from point-min."
  (goto-char (point-min))
  (re-search-forward re nil nil (or count 1))
  (match-end 0))

(defun verilog-highlight-begin-end-tests--bounds (re &optional count)
  "Return the bounds of the COUNT'th (default 1) match of RE from point-min.
The value has the same shape as a `verilog-highlight-begin-end--scan'
result: a cons cell of buffer positions."
  (goto-char (point-min))
  (re-search-forward re nil nil (or count 1))
  (cons (match-beginning 0) (match-end 0)))

(ert-deftest verilog-highlight-begin-end-scan-simple-forward ()
  "A begin/end pair matches forward from just after \"begin\"."
  (verilog-highlight-begin-end-tests--with-buffer "begin\n  a = 1;\nend\n"
    (should (equal (verilog-highlight-begin-end--scan
                     (verilog-highlight-begin-end-tests--pos-after "\\_<begin\\_>") 1)
                    (verilog-highlight-begin-end-tests--bounds "\\_<end\\_>")))))

(ert-deftest verilog-highlight-begin-end-scan-simple-backward ()
  "A begin/end pair matches backward from the start of \"end\"."
  (verilog-highlight-begin-end-tests--with-buffer "begin\n  a = 1;\nend\n"
    (should (equal (verilog-highlight-begin-end--scan
                     (verilog-highlight-begin-end-tests--pos-before "\\_<end\\_>") -1)
                    (verilog-highlight-begin-end-tests--bounds "\\_<begin\\_>")))))

(ert-deftest verilog-highlight-begin-end-scan-nested-two-levels-forward ()
  "The outer begin matches the outer (last) end, skipping the inner pair."
  (verilog-highlight-begin-end-tests--with-buffer
      "begin\n  begin\n    a = 1;\n  end\nend\n"
    (should (equal (verilog-highlight-begin-end--scan
                     (verilog-highlight-begin-end-tests--pos-after "\\_<begin\\_>" 1) 1)
                    (verilog-highlight-begin-end-tests--bounds "\\_<end\\_>" 2)))
    (should (equal (verilog-highlight-begin-end--scan
                     (verilog-highlight-begin-end-tests--pos-after "\\_<begin\\_>" 2) 1)
                    (verilog-highlight-begin-end-tests--bounds "\\_<end\\_>" 1)))))

(ert-deftest verilog-highlight-begin-end-scan-nested-two-levels-backward ()
  "The outer end matches the outer (first) begin, skipping the inner pair."
  (verilog-highlight-begin-end-tests--with-buffer
      "begin\n  begin\n    a = 1;\n  end\nend\n"
    (should (equal (verilog-highlight-begin-end--scan
                     (verilog-highlight-begin-end-tests--pos-before "\\_<end\\_>" 2) -1)
                    (verilog-highlight-begin-end-tests--bounds "\\_<begin\\_>" 1)))
    (should (equal (verilog-highlight-begin-end--scan
                     (verilog-highlight-begin-end-tests--pos-before "\\_<end\\_>" 1) -1)
                    (verilog-highlight-begin-end-tests--bounds "\\_<begin\\_>" 2)))))

(ert-deftest verilog-highlight-begin-end-scan-nested-three-levels ()
  "Three nested pairs still match innermost-to-outermost correctly."
  (verilog-highlight-begin-end-tests--with-buffer
      "begin\n  begin\n    begin\n      a = 1;\n    end\n  end\nend\n"
    (should (equal (verilog-highlight-begin-end--scan
                     (verilog-highlight-begin-end-tests--pos-after "\\_<begin\\_>" 1) 1)
                    (verilog-highlight-begin-end-tests--bounds "\\_<end\\_>" 3)))
    (should (equal (verilog-highlight-begin-end--scan
                     (verilog-highlight-begin-end-tests--pos-after "\\_<begin\\_>" 2) 1)
                    (verilog-highlight-begin-end-tests--bounds "\\_<end\\_>" 2)))
    (should (equal (verilog-highlight-begin-end--scan
                     (verilog-highlight-begin-end-tests--pos-after "\\_<begin\\_>" 3) 1)
                    (verilog-highlight-begin-end-tests--bounds "\\_<end\\_>" 1)))))

(ert-deftest verilog-highlight-begin-end-scan-end-family-not-matched ()
  "`endcase' does not count as the closing `end' of a begin block."
  (verilog-highlight-begin-end-tests--with-buffer
      "begin\n  case (x)\n    1: y = 1;\n  endcase\nend\n"
    (should (equal (verilog-highlight-begin-end--scan
                     (verilog-highlight-begin-end-tests--pos-after "\\_<begin\\_>") 1)
                    (verilog-highlight-begin-end-tests--bounds "\\_<end\\_>")))))

(ert-deftest verilog-highlight-begin-end-scan-line-comment-skipped ()
  "A \"begin\" inside a // comment does not shift the match."
  (verilog-highlight-begin-end-tests--with-buffer
      "begin\n  // begin nested\n  a = 1;\nend\n"
    (should (equal (verilog-highlight-begin-end--scan
                     (verilog-highlight-begin-end-tests--pos-after "\\_<begin\\_>") 1)
                    (verilog-highlight-begin-end-tests--bounds "\\_<end\\_>")))))

(ert-deftest verilog-highlight-begin-end-scan-block-comment-skipped ()
  "An \"end\" inside a /* */ comment does not close the block early."
  (verilog-highlight-begin-end-tests--with-buffer
      "begin\n  /* end */\n  a = 1;\nend\n"
    (should (equal (verilog-highlight-begin-end--scan
                     (verilog-highlight-begin-end-tests--pos-after "\\_<begin\\_>") 1)
                    (verilog-highlight-begin-end-tests--bounds "\\_<end\\_>" 2)))))

(ert-deftest verilog-highlight-begin-end-scan-string-skipped ()
  "An \"end\" inside a string literal does not close the block early."
  (verilog-highlight-begin-end-tests--with-buffer
      "begin\n  s = \"end\";\n  a = 1;\nend\n"
    (should (equal (verilog-highlight-begin-end--scan
                     (verilog-highlight-begin-end-tests--pos-after "\\_<begin\\_>") 1)
                    (verilog-highlight-begin-end-tests--bounds "\\_<end\\_>" 2)))))

(ert-deftest verilog-highlight-begin-end-scan-commented-end-does-not-close-early ()
  "A commented \"end\" before a real nested pair does not close the outer block early."
  (verilog-highlight-begin-end-tests--with-buffer
      "begin\n  // end\n  begin\n    a = 1;\n  end\nend\n"
    (should (equal (verilog-highlight-begin-end--scan
                     (verilog-highlight-begin-end-tests--pos-after "\\_<begin\\_>" 1) 1)
                    (verilog-highlight-begin-end-tests--bounds "\\_<end\\_>" 3)))))

(ert-deftest verilog-highlight-begin-end-scan-commented-begin-does-not-leave-unmatched ()
  "A commented \"begin\" does not require a second real \"end\" to match."
  (verilog-highlight-begin-end-tests--with-buffer
      "begin\n  // begin\n  a = 1;\nend\n"
    (should (equal (verilog-highlight-begin-end--scan
                     (verilog-highlight-begin-end-tests--pos-after "\\_<begin\\_>" 1) 1)
                    (verilog-highlight-begin-end-tests--bounds "\\_<end\\_>")))))

(ert-deftest verilog-highlight-begin-end-scan-named-block ()
  "A labelled `begin : label' block still matches its `end'."
  (verilog-highlight-begin-end-tests--with-buffer "begin : blk\n  a = 1;\nend\n"
    (should (equal (verilog-highlight-begin-end--scan
                     (verilog-highlight-begin-end-tests--pos-after "\\_<begin\\_>") 1)
                    (verilog-highlight-begin-end-tests--bounds "\\_<end\\_>")))))

(ert-deftest verilog-highlight-begin-end-scan-unmatched-returns-nil ()
  "An unmatched `begin' returns nil instead of hanging or matching wrongly."
  (verilog-highlight-begin-end-tests--with-buffer "begin\n  a = 1;\n"
    (should (null (verilog-highlight-begin-end--scan
                    (verilog-highlight-begin-end-tests--pos-after "\\_<begin\\_>") 1)))))

(ert-deftest verilog-highlight-begin-end-scan-uppercase-not-matched ()
  "Uppercase BEGIN/END are not Verilog keywords and must not match."
  (verilog-highlight-begin-end-tests--with-buffer "BEGIN\n  a = 1;\nEND\n"
    (should (null (verilog-highlight-begin-end--scan (point-min) 1)))))

(ert-deftest verilog-highlight-begin-end-update-ignores-commented-keyword ()
  "Point on a commented-out keyword highlights nothing."
  (verilog-highlight-begin-end-tests--with-buffer "// begin\n  a = 1;\nend\n"
    (goto-char (verilog-highlight-begin-end-tests--pos-before "\\_<begin\\_>"))
    (verilog-highlight-begin-end--update)
    (should (null verilog-highlight-begin-end--overlays))))

(provide 'test-scan)
;;; test-scan.el ends here
