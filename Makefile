.DEFAULT_GOAL := help
TMPDIR := $(CURDIR)/.work/tmp
BUILDLIB := sh bootstrap/buildlib-tasks
INFRA := .tools/bin/xsh infra/infra.xsh --
export TMPDIR

.PHONY: help setup check lint test clean infra-login infra-plan infra-apply infra-output

help:
	@printf '%s\n' \
	  'make setup         install the pinned toolchain into .tools/bin' \
	  'make check         everything lint and test do' \
	  'make lint          type-check the XSH code and check the OpenTofu formatting' \
	  'make test          type-check and run the offline tests' \
	  'make clean         remove the toolchain links; make setup restores them' \
	  'make infra-login   sign in to Google Cloud with the personal account' \
	  'make infra-plan    preview infrastructure changes and save the plan; changes nothing' \
	  'make infra-apply   show the saved plan, ask, then apply exactly that' \
	  'make infra-output  print the recorded addresses'

$(TMPDIR):
	@mkdir -p "$@"

setup: | $(TMPDIR)
	@$(BUILDLIB) tools/setup.xsh

check lint test: | $(TMPDIR)
	@$(BUILDLIB) tools/tasks.xsh run $@

clean:
	@rm -rf .tools

.tools/bin/xsh:
	@echo 'run: make setup' >&2; exit 1

infra-login infra-plan infra-apply infra-output: | .tools/bin/xsh
	@$(INFRA) $(@:infra-%=%)
