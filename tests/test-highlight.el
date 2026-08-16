;;; test-highlight.el --- ERT tests for the begin/end highlight lifecycle -*- lexical-binding: t; -*-
;;; Commentary:

;; Tests for how the highlight is put up and, above all, taken down:
;; overlay geometry per `verilog-highlight-begin-end-style', clearing
;; from a buffer point has already left, reclaiming overlays whose
;; record was lost, and surviving an error in `post-command-hook'.
;;
;; The buffer helpers are deliberately local to this file rather than
;; shared with test-scan.el: files in this repo do not depend on each
;; other, and neither do their tests.

;;; Code:

(require 'ert)
(require 'cl-lib)
(require 'verilog-mode)
(require 'verilog-highlight-begin-end)

(defmacro verilog-highlight-begin-end-highlight-tests--with-buffer (content &rest body)
  "Run BODY in a temp buffer holding CONTENT with Verilog syntax."
  (declare (indent 1))
  `(with-temp-buffer
     (set-syntax-table verilog-mode-syntax-table)
     (insert ,content)
     (let ((verilog-highlight-begin-end--overlays nil))
       ,@body)))

(defun verilog-highlight-begin-end-highlight-tests--pos-before (re)
  "Return the start of the first match of RE from point-min."
  (save-excursion
    (goto-char (point-min))
    (re-search-forward re)
    (match-beginning 0)))

(defun verilog-highlight-begin-end-highlight-tests--pos-after (re)
  "Return the end of the first match of RE from point-min."
  (save-excursion
    (goto-char (point-min))
    (re-search-forward re)
    (match-end 0)))

(defun verilog-highlight-begin-end-highlight-tests--regions ()
  "Return the highlighted regions, as a sorted list of (START . END)."
  (sort (mapcar (lambda (overlay)
                  (cons (overlay-start overlay) (overlay-end overlay)))
                verilog-highlight-begin-end--overlays)
        #'car-less-than-car))

(ert-deftest verilog-highlight-begin-end-expression-style-covers-block-body ()
  "The `expression' style highlights everything between the keywords."
  (verilog-highlight-begin-end-highlight-tests--with-buffer
      "begin\n  a = 1;\nend\n"
    (let ((verilog-highlight-begin-end-style 'expression))
      (goto-char (point-min))
      (verilog-highlight-begin-end--update)
      (should (equal (verilog-highlight-begin-end-highlight-tests--regions)
                     (list (cons (verilog-highlight-begin-end-highlight-tests--pos-after
                                  "\\_<begin\\_>")
                                 (verilog-highlight-begin-end-highlight-tests--pos-before
                                  "\\_<end\\_>"))))))))

(ert-deftest verilog-highlight-begin-end-keywords-style-covers-both-keywords ()
  "The `keywords' style highlights the two keywords and nothing else."
  (verilog-highlight-begin-end-highlight-tests--with-buffer
      "begin\n  a = 1;\nend\n"
    (let ((verilog-highlight-begin-end-style 'keywords))
      (goto-char (point-min))
      (verilog-highlight-begin-end--update)
      (should (equal (verilog-highlight-begin-end-highlight-tests--regions)
                     (list (cons (verilog-highlight-begin-end-highlight-tests--pos-before
                                  "\\_<begin\\_>")
                                 (verilog-highlight-begin-end-highlight-tests--pos-after
                                  "\\_<begin\\_>"))
                           (cons (verilog-highlight-begin-end-highlight-tests--pos-before
                                  "\\_<end\\_>")
                                 (verilog-highlight-begin-end-highlight-tests--pos-after
                                  "\\_<end\\_>"))))))))

(ert-deftest verilog-highlight-begin-end-update-clears-previous-highlight ()
  "Moving point off the keyword takes the previous highlight down."
  (verilog-highlight-begin-end-highlight-tests--with-buffer
      "begin\n  a = 1;\nend\n"
    (goto-char (point-min))
    (verilog-highlight-begin-end--update)
    (should verilog-highlight-begin-end--overlays)
    (goto-char (verilog-highlight-begin-end-highlight-tests--pos-before "a = 1"))
    (verilog-highlight-begin-end--update)
    (should (null verilog-highlight-begin-end--overlays))
    (should (null (overlays-in (point-min) (point-max))))))

(ert-deftest verilog-highlight-begin-end-pair-at-point-nil-away-from-keywords ()
  "Point in the middle of a block is not at a pair."
  (verilog-highlight-begin-end-highlight-tests--with-buffer
      "begin\n  a = 1;\nend\n"
    (goto-char (verilog-highlight-begin-end-highlight-tests--pos-before "a = 1"))
    (should (null (verilog-highlight-begin-end--pair-at-point)))))

(ert-deftest verilog-highlight-begin-end-fork-join-highlighted-from-opener ()
  "Point before `fork' highlights through to the closing `join_none'."
  (verilog-highlight-begin-end-highlight-tests--with-buffer
      "fork\n  a = 1;\njoin_none\n"
    (goto-char (point-min))
    (verilog-highlight-begin-end--update)
    (should (equal (verilog-highlight-begin-end-highlight-tests--regions)
                   (list (cons (verilog-highlight-begin-end-highlight-tests--pos-after
                                "\\_<fork\\_>")
                               (verilog-highlight-begin-end-highlight-tests--pos-before
                                "\\_<join_none\\_>")))))))

(ert-deftest verilog-highlight-begin-end-fork-join-highlighted-from-closer ()
  "Point right after `join' highlights back to its `fork'."
  (verilog-highlight-begin-end-highlight-tests--with-buffer
      "fork\n  a = 1;\njoin\n"
    (goto-char (verilog-highlight-begin-end-highlight-tests--pos-after "\\_<join\\_>"))
    (verilog-highlight-begin-end--update)
    (should (equal (verilog-highlight-begin-end-highlight-tests--regions)
                   (list (cons (verilog-highlight-begin-end-highlight-tests--pos-after
                                "\\_<fork\\_>")
                               (verilog-highlight-begin-end-highlight-tests--pos-before
                                "\\_<join\\_>")))))))

(ert-deftest verilog-highlight-begin-end-interleaved-blocks-keep-their-own-pair ()
  "A `begin' inside a fork block still matches its own `end'."
  (verilog-highlight-begin-end-highlight-tests--with-buffer
      "fork\n  begin\n    a = 1;\n  end\njoin\n"
    (goto-char (verilog-highlight-begin-end-highlight-tests--pos-before "\\_<begin\\_>"))
    (verilog-highlight-begin-end--update)
    (should (equal (verilog-highlight-begin-end-highlight-tests--regions)
                   (list (cons (verilog-highlight-begin-end-highlight-tests--pos-after
                                "\\_<begin\\_>")
                               (verilog-highlight-begin-end-highlight-tests--pos-before
                                "\\_<end\\_>")))))))

(ert-deftest verilog-highlight-begin-end-partial-join-keyword-not-a-closer ()
  "Point after the `join' inside `join_any' is not at a closing keyword."
  (verilog-highlight-begin-end-highlight-tests--with-buffer
      "fork\n  a = 1;\njoin_any\n"
    (goto-char (+ 4 (verilog-highlight-begin-end-highlight-tests--pos-before
                     "\\_<join_any\\_>")))
    (should (null (verilog-highlight-begin-end--pair-at-point)))))

(ert-deftest verilog-highlight-begin-end-post-command-clears-from-another-buffer ()
  "A command run after leaving the Verilog buffer clears its highlight.
This is the case a buffer-local `post-command-hook' cannot cover:
switching buffers, selecting another window, or entering the
minibuffer runs the next command somewhere else entirely."
  (let ((verilog-highlight-begin-end--overlays nil)
        (source (generate-new-buffer " *verilog-highlight-begin-end-test*")))
    (unwind-protect
        (progn
          (with-current-buffer source
            (set-syntax-table verilog-mode-syntax-table)
            (insert "begin\n  a = 1;\nend\n")
            (goto-char (point-min))
            (verilog-highlight-begin-end--update)
            (should verilog-highlight-begin-end--overlays))
          (with-temp-buffer
            (verilog-highlight-begin-end--post-command))
          (should (null verilog-highlight-begin-end--overlays))
          (should (null (with-current-buffer source
                          (overlays-in (point-min) (point-max))))))
      (kill-buffer source))))

(ert-deftest verilog-highlight-begin-end-sweep-reclaims-orphaned-overlays ()
  "The sweep deletes overlays that are no longer on the overlay list.
That list is what a lost buffer state (a major-mode change,
`revert-buffer') used to take with it, stranding the overlays."
  (verilog-highlight-begin-end-highlight-tests--with-buffer
      "begin\n  a = 1;\nend\n"
    (goto-char (point-min))
    (verilog-highlight-begin-end--update)
    (should verilog-highlight-begin-end--overlays)
    (setq verilog-highlight-begin-end--overlays nil)
    (should (overlays-in (point-min) (point-max)))
    (verilog-highlight-begin-end--sweep-buffer)
    (should (null (overlays-in (point-min) (point-max))))))

(ert-deftest verilog-highlight-begin-end-post-command-survives-an-error ()
  "An error while updating is demoted, and clears rather than freezes.
An error signalled out of `post-command-hook' makes Emacs drop the
function from the hook, which would leave the last highlight up for
good."
  (verilog-highlight-begin-end-highlight-tests--with-buffer
      "begin\n  a = 1;\nend\n"
    (goto-char (point-min))
    (verilog-highlight-begin-end--update)
    (should verilog-highlight-begin-end--overlays)
    (let ((inhibit-message t))
      (setq-local verilog-highlight-begin-end-mode t)
      (cl-letf (((symbol-function 'verilog-highlight-begin-end--pair-at-point)
                 (lambda () (error "Simulated failure"))))
        (verilog-highlight-begin-end--post-command)))
    (should (null verilog-highlight-begin-end--overlays))
    (should (null (overlays-in (point-min) (point-max))))))

(provide 'test-highlight)
;;; test-highlight.el ends here
