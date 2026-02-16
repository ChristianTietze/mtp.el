EMACS         ?= emacs
INIT_DIR      := --init-directory=$(CURDIR)/dev
BATCH         := $(EMACS) $(INIT_DIR) --batch --eval '(add-to-list '"'"'load-path "$(CURDIR)/lisp")'
MODULE_SUFFIX := $(shell $(BATCH) --eval '(princ module-file-suffix)')
EMACS_INCLUDE ?= $(shell $(EMACS) --batch --eval '(princ (catch '"'"'found (dolist (rel '"'"'("../../../include" "../../include" "../include" "/usr/local/include" "/usr/include")) (let ((path (expand-file-name rel invocation-directory))) (when (file-exists-p (expand-file-name "emacs-module.h" path)) (throw '"'"'found path)))) ""))' 2>/dev/null)

SRCS     := lisp/mtp.el lisp/mtp-tramp.el lisp/mtp-backend.el lisp/mtp-module.el
TESTS    := test/mtp-test.el

.PHONY: all compile lint test test-module test-integ test-integ-tmux test-visual inspect tools module check-module interactive eval clean \
       prl-start prl-stop prl-ssh prl-sync prl-test prl-eval prl-visual prl-integ prl-logs-tail prl-logs-copy

all: compile lint test

compile:
	$(BATCH) --eval '(setq byte-compile-error-on-warn t)' \
	  -f batch-byte-compile lisp/mtp-backend.el lisp/mtp-module.el lisp/mtp-tramp.el lisp/mtp.el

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
	      (dolist (f '(\"lisp/mtp.el\" \"lisp/mtp-tramp.el\" \"lisp/mtp-backend.el\" \"lisp/mtp-module.el\")) \
	        (checkdoc-file f)) \
	      (when (> warning-count 0) (kill-emacs 1)))))"

test:
	$(BATCH) -l ert \
	  -l test/test-helper.el \
	  -l mtp-backend.el -l mtp-tramp.el -l mtp.el \
	  -l $(TESTS) \
	  --eval '(ert-run-tests-batch-and-exit '"'"'(and "^mtp-test-" (not "^mtp-test-module-")))'

test-module:
	$(BATCH) -l ert \
	  -l test/test-helper.el \
	  -l mtp-backend.el -l mtp-tramp.el -l mtp.el \
	  -l $(TESTS) \
	  --eval '(ert-run-tests-batch-and-exit "^mtp-test-module-")'

test-integ:
	sh test/test-integ.sh

test-integ-tmux:
	sh test/test-integ-tmux.sh

test-visual:
	sh test/test-visual.sh

inspect:
	sh tools/mtp-inspect.sh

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
	$(CC) -shared -fpic -std=c11 -Wall -Wextra -Wpedantic -I$(EMACS_INCLUDE) $(shell pkg-config --cflags libmtp) -o lisp/mtp-module$(MODULE_SUFFIX) lisp/mtp-module.c $(shell pkg-config --libs libmtp) -Wl,-rpath,$(shell pkg-config --variable=libdir libmtp)
	@echo "Module built: lisp/mtp-module$(MODULE_SUFFIX)"
	@echo "Linked libmtp version: $$(pkg-config --modversion libmtp)"

check-module:
	$(BATCH) --eval "(progn \
	  (require 'mtp-module) \
	  (prin1 (mtp-module-backend-info)))"

DAEMON_NAME := mtp-dev
INTERACTIVE_RUN_DIR := test/.run/interactive

interactive:
	@mkdir -p $(INTERACTIVE_RUN_DIR)
	@echo "Server name: $(DAEMON_NAME)"
	@echo "Eval with:    make eval EXPR='(mtp-devices)'"
	@echo "Stop with:    make eval EXPR='(kill-emacs)'"
	@echo ""
	@echo "Logs:  $(CURDIR)/$(INTERACTIVE_RUN_DIR)/"
	@echo "  tail -f $(CURDIR)/$(INTERACTIVE_RUN_DIR)/messages.log"
	@echo ""
	$(EMACS) $(INIT_DIR) \
	  --eval '(setq server-name "$(DAEMON_NAME)")' \
	  -f server-start \
	  --load dev/interactive-debug-init.el \
	  --eval '(mtp-list-devices)' \
	  2>&1 | tee $(INTERACTIVE_RUN_DIR)/stderr.log

eval:
	emacsclient -s $(DAEMON_NAME) -e '$(EXPR)'

PRL_VM       := mtp-test
PRL_KEY      := /tmp/mtp-vm-key
PRL_USB_DEV  := Supernote Nomad \#3
PRL_IP       = $(shell prlctl list -i $(PRL_VM) 2>/dev/null | sed -n 's/.*IP Addresses: \([0-9.]*\).*/\1/p')
PRL_SSH      = ssh -i $(PRL_KEY) -o StrictHostKeyChecking=no mtpdev@$(PRL_IP)

prl-start:
	@prlctl status $(PRL_VM) 2>/dev/null | grep -q running || prlctl start $(PRL_VM)
	@sleep 3
	@prlctl set $(PRL_VM) --device-connect '$(PRL_USB_DEV)' 2>/dev/null || true
	@echo "VM running at $(PRL_IP)"

prl-stop:
	prlctl stop $(PRL_VM)

prl-ssh: prl-sync
	$(PRL_SSH) -t 'cd ~/mtp.el && if command -v tmux >/dev/null 2>&1; then tmux attach -t mtp-dev 2>/dev/null || tmux new-session -s mtp-dev "make interactive"; else make interactive; fi'

prl-sync:
	@tar -C $(CURDIR) -cf - --exclude='.vm' --exclude='.git' --exclude='*.elc' --exclude='*.dylib' --exclude='*.so' . 2>/dev/null | \
	  $(PRL_SSH) 'mkdir -p ~/mtp.el && tar -C ~/mtp.el -xf -' 2>/dev/null

prl-test: prl-sync
	$(PRL_SSH) 'cd ~/mtp.el && make all'

prl-eval: prl-sync
	$(PRL_SSH) 'cd ~/mtp.el && emacs --batch --init-directory=dev -L lisp -l mtp.el --eval '"'"'$(EXPR)'"'"'' 2>&1

prl-visual: prl-sync
	$(PRL_SSH) -t 'cd ~/mtp.el && make test-visual'

prl-integ: prl-sync
	$(PRL_SSH) -t 'cd ~/mtp.el && make test-integ'

prl-logs-tail:
	@$(PRL_SSH) -t 'tail -n 200 -F ~/mtp.el/test/.run/interactive/messages.log'

PRL_LOG_DIR := .prl/logs/latest
prl-logs-copy:
	@mkdir -p $(PRL_LOG_DIR)
	@$(PRL_SSH) 'tar -C ~/mtp.el/test/.run -cf - . 2>/dev/null' | tar -C $(PRL_LOG_DIR) -xf -
	@echo "Logs copied to $(PRL_LOG_DIR)"

clean:
	rm -f lisp/*.elc tools/mtp-send lisp/mtp-module$(MODULE_SUFFIX)
