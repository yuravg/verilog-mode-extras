# Build/CI Makefile for verilog-mode-extras.
#
# Unlike a single-package Makefile, this repo holds N independent .el files
# at the root (one per extra), so compile/checkdoc iterate over all of them
# rather than a single named PACKAGE.
#
# Targets: make help | compile | checkdoc | test | ci | clean

.PHONY: help compile checkdoc test ci clean

.DEFAULT_GOAL := help

# All extras at the repo root (each is independent; see .claude/CLAUDE.md).
PACKAGES := $(wildcard *.el)
TEST_SUITE := tests/test-suite.el
TEST_COUNT := $(shell grep -rho 'ert-deftest' tests/ 2>/dev/null | wc -l | tr -d ' ')

EMACS ?= emacs
BATCH := $(EMACS) --batch

help:
	@echo "verilog-mode-extras - Makefile targets"
	@echo ""
	@echo "Development:"
	@echo "  make compile       Byte-compile all extras ($(words $(PACKAGES)) file(s))"
	@echo "  make clean         Remove generated files"
	@echo ""
	@echo "Quality checks:"
	@echo "  make checkdoc      Check documentation strings on all extras"
	@echo "  make test          Run ERT unit tests ($(TEST_COUNT) tests)"
	@echo ""
	@echo "CI:"
	@echo "  make ci            Run clean, compile, checkdoc, test"
	@echo ""

compile:
	@for f in $(PACKAGES); do \
		echo "Byte-compiling $$f..."; \
		$(BATCH) --eval "(setq byte-compile-error-on-warn t)" \
		  -f batch-byte-compile $$f || exit 1; \
	done
	@echo "Compilation successful"

checkdoc:
	@for f in $(PACKAGES); do \
		echo "Running checkdoc on $$f..."; \
		$(BATCH) --eval "\
		(progn \
		  (require 'checkdoc) \
		  (let ((checkdoc-diagnostic-buffer \"*chk*\") (issues 0) (output \"\")) \
		    (checkdoc-file \"$$f\") \
		    (when (get-buffer \"*chk*\") \
		      (with-current-buffer \"*chk*\" \
		        (unless (zerop (buffer-size)) \
		          (setq issues (count-lines (point-min) (point-max))) \
		          (setq output (buffer-string))))) \
		    (when (get-buffer \"*Warnings*\") \
		      (with-current-buffer \"*Warnings*\" \
		        (unless (zerop (buffer-size)) \
		          (setq issues (+ issues (count-lines (point-min) (point-max)))) \
		          (setq output (concat output (buffer-string)))))) \
		    (if (> issues 0) \
		        (progn \
		          (message \"checkdoc: %d issue(s) found in $$f:\" issues) \
		          (message \"%s\" output) \
		          (kill-emacs 1)) \
		      (message \"checkdoc: $$f OK (no issues)\"))))" || exit 1; \
	done

test:
	@if [ -f $(TEST_SUITE) ]; then \
		$(BATCH) -l ert -l $(TEST_SUITE) -f ert-run-tests-batch-and-exit; \
	else \
		echo "No tests found."; \
	fi

ci: clean compile checkdoc test
	@echo ""
	@echo "All CI checks passed!"

clean:
	@echo "Cleaning generated files..."
	@rm -f *.elc *~ tests/*.elc tests/*~
	@echo "Clean complete"
