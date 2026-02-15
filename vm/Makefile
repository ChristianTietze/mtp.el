VM_MAKE_DIR := $(abspath $(dir $(lastword $(MAKEFILE_LIST))))
ROOT_DIR ?= $(abspath $(VM_MAKE_DIR)/..)
VM_SCRIPTS_DIR ?= $(ROOT_DIR)/dev/vm

.PHONY: vm-quickstart vm-ssh vm-stop vm-logs-tail vm-logs-copy vm-doctor vm-eval

vm-quickstart:
	sh "$(VM_SCRIPTS_DIR)/quickstart.sh"

vm-ssh:
	sh "$(VM_SCRIPTS_DIR)/ssh.sh"

vm-stop:
	sh "$(VM_SCRIPTS_DIR)/stop.sh"

vm-logs-tail:
	sh "$(VM_SCRIPTS_DIR)/logs-tail.sh"

vm-logs-copy:
	sh "$(VM_SCRIPTS_DIR)/logs-copy.sh"

vm-doctor:
	sh "$(VM_SCRIPTS_DIR)/doctor.sh"

vm-eval:
	sh "$(VM_SCRIPTS_DIR)/eval.sh"
