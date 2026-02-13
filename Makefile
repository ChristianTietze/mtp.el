EMACS    ?= emacs
INIT_DIR := --init-directory=$(CURDIR)/dev
BATCH    := $(EMACS) $(INIT_DIR) --batch

SRCS     := mtp.el mtp-tramp.el mtp-backend.el
TESTS    := test/mtp-test.el

.PHONY: all compile lint test test-integ tools clean

all: compile lint test

compile:
	$(BATCH) --eval '(setq byte-compile-error-on-warn t)' \
	  --eval '(add-to-list '"'"'load-path ".")' \
	  -f batch-byte-compile mtp-backend.el mtp-tramp.el mtp.el

lint: lint-package lint-checkdoc

lint-package:
	$(BATCH) -l dev/run-lint.el

lint-checkdoc:
	$(BATCH) --eval "(progn \
	  (require 'checkdoc) \
	  (setq sentence-end-double-space nil) \
	  (let ((warning-count 0)) \
	    (cl-letf (((symbol-function 'lwarn) \
	              (lambda (_type _level msg &rest args) \
	                (message \"%s\" (apply #'format-message msg args)) \
	                (setq warning-count (1+ warning-count))))) \
	      (dolist (f '(\"mtp.el\" \"mtp-tramp.el\" \"mtp-backend.el\")) \
	        (checkdoc-file f)) \
	      (when (> warning-count 0) (kill-emacs 1)))))"

test:
	$(BATCH) -l ert \
	  -l test/test-helper.el \
	  -l mtp-backend.el -l mtp-tramp.el -l mtp.el \
	  -l $(TESTS) \
	  --eval '(ert-run-tests-batch-and-exit "^mtp-test-")'

test-integ:
	sh test/test-integ.sh

tools:
	@if ! pkg-config --exists libmtp; then \
		echo "Error: libmtp not found. Install with: brew install libmtp"; \
		exit 1; \
	fi
	$(CC) -Wall -Wextra -std=c99 $(shell pkg-config --cflags libmtp) -o tools/mtp-send tools/mtp-send.c $(shell pkg-config --libs libmtp)

clean:
	rm -f *.elc tools/mtp-send
