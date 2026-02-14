EMACS         ?= emacs
INIT_DIR      := --init-directory=$(CURDIR)/dev
BATCH         := $(EMACS) $(INIT_DIR) --batch
MODULE_SUFFIX := $(shell $(BATCH) --eval '(princ module-file-suffix)')
EMACS_INCLUDE ?= $(shell $(EMACS) --batch --eval '(princ (catch '"'"'found (dolist (rel '"'"'("../../../include" "../../include" "../include" "/usr/local/include" "/usr/include")) (let ((path (expand-file-name rel invocation-directory))) (when (file-exists-p (expand-file-name "emacs-module.h" path)) (throw '"'"'found path)))) ""))' 2>/dev/null)

SRCS     := mtp.el mtp-tramp.el mtp-backend.el mtp-module.el
TESTS    := test/mtp-test.el

.PHONY: all compile lint test test-module test-integ tools module check-module interactive eval clean

all: compile lint test

compile:
	$(BATCH) --eval '(setq byte-compile-error-on-warn t)' \
	  --eval '(add-to-list '"'"'load-path ".")' \
	  -f batch-byte-compile mtp-backend.el mtp-module.el mtp-tramp.el mtp.el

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
	      (dolist (f '(\"mtp.el\" \"mtp-tramp.el\" \"mtp-backend.el\" \"mtp-module.el\")) \
	        (checkdoc-file f)) \
	      (when (> warning-count 0) (kill-emacs 1)))))"

test:
	$(BATCH) -l ert \
	  -l test/test-helper.el \
	  -l mtp-backend.el -l mtp-tramp.el -l mtp.el \
	  -l $(TESTS) \
	  --eval '(ert-run-tests-batch-and-exit "^mtp-test-")'

test-module:
	$(BATCH) -l ert \
	  --eval '(add-to-list '"'"'load-path ".")' \
	  -l test/test-helper.el \
	  -l mtp-backend.el -l mtp-tramp.el -l mtp.el \
	  -l $(TESTS) \
	  --eval '(ert-run-tests-batch-and-exit "^mtp-test-module-")'

test-integ:
	sh test/test-integ.sh

tools:
	@if ! pkg-config --atleast-version=1.1.0 libmtp; then \
		echo "Error: libmtp >= 1.1.0 not found. Install with: brew install libmtp"; \
		exit 1; \
	fi
	$(CC) -Wall -Wextra -std=c99 $(shell pkg-config --cflags libmtp) -o tools/mtp-send tools/mtp-send.c $(shell pkg-config --libs libmtp)

module:
	@if ! pkg-config --atleast-version=1.1.0 libmtp; then \
		echo "Skipping module build: libmtp >= 1.1.0 not found"; \
		exit 0; \
	fi
	@if [ -z "$(EMACS_INCLUDE)" ]; then \
		echo "Error: emacs-module.h not found. Install Emacs with module support or set EMACS_INCLUDE=/path/to/include"; \
		exit 1; \
	fi
	$(CC) -shared -fpic -std=c11 -Wall -Wextra -Wpedantic -I$(EMACS_INCLUDE) $(shell pkg-config --cflags libmtp) -o mtp-module$(MODULE_SUFFIX) mtp-module.c $(shell pkg-config --libs libmtp)
	@echo "Module built: mtp-module$(MODULE_SUFFIX)"
	@echo "Linked libmtp version: $$(pkg-config --modversion libmtp)"

check-module:
	$(BATCH) --eval "(progn \
	  (add-to-list 'load-path \".\") \
	  (require 'mtp-module) \
	  (prin1 (mtp-module-backend-info)))"

DAEMON_NAME := mtp-dev

interactive:
	@echo "Server name: $(DAEMON_NAME)"
	@echo "Eval with:    make eval EXPR='(mtp-devices)'"
	@echo "Stop with:    make eval EXPR='(kill-emacs)'"
	$(EMACS) $(INIT_DIR) \
	  --eval '(add-to-list '"'"'load-path ".")' \
	  --eval '(setq server-name "$(DAEMON_NAME)")' \
	  -f server-start

eval:
	emacsclient -s $(DAEMON_NAME) -e '$(EXPR)'

clean:
	rm -f *.elc tools/mtp-send mtp-module$(MODULE_SUFFIX)
