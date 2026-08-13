;;; test-suite.el --- Batch entry point for verilog-mode-extras ERT tests -*- lexical-binding: t; -*-
;;; Commentary:

;; Loads every tests/test-*.el file, then runs the full ERT suite in
;; batch mode.  Invoked via `make test'.

;;; Code:

(require 'ert)

(defvar verilog-mode-extras--tests-dir
  (file-name-directory (or load-file-name buffer-file-name))
  "Directory this file lives in, so paths work under any invocation.")

(add-to-list 'load-path
             (file-name-directory
              (directory-file-name verilog-mode-extras--tests-dir)))

(dolist (file (sort (file-expand-wildcards
                     (expand-file-name "test-*.el" verilog-mode-extras--tests-dir))
                    #'string<))
  (unless (equal (file-name-nondirectory file) "test-suite.el")
    (load file nil t)))

(when noninteractive
  (ert-run-tests-batch-and-exit))

(provide 'test-suite)
;;; test-suite.el ends here
