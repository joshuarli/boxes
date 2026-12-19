.DEFAULT_GOAL := help
TMPDIR := $(CURDIR)/.work/tmp
BUILDLIB := sh bootstrap/buildlib-tasks
INFRA := .tools/bin/xsh infra/infra.xsh --
export TMPDIR

.PHONY: help setup check infra-login infra-plan infra-apply infra-output

help:
	@printf '%s\n' \
	  'make setup         install the pinned toolchain into .tools/bin' \
	  'make check         type-check and run the offline tests' \
	  'make infra-login   sign in to Google Cloud with the personal account' \
	  'make infra-plan    preview infrastructure changes; changes nothing' \
	  'make infra-apply   show the plan, ask, then apply it' \
	  'make infra-output  print the recorded addresses'

$(TMPDIR):
	@mkdir -p "$@"

setup: | $(TMPDIR)
	@$(BUILDLIB) tools/setup.xsh

check: | $(TMPDIR)
	@$(BUILDLIB) tools/tasks.xsh run check

.tools/bin/xsh:
	@echo 'run: make setup' >&2; exit 1

infra-login infra-plan infra-apply infra-output: | .tools/bin/xsh
	@$(INFRA) $(@:infra-%=%)
