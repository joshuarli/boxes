.DEFAULT_GOAL := help
TMPDIR := $(CURDIR)/.work/tmp
# The tests start tmux, whose socket paths may have about 100 bytes. A checkout inside an environment is too deep.
TEST_TMPDIR := $(HOME)/.s/boxes
BUILDLIB := sh bootstrap/buildlib-tasks
INFRA := .tools/bin/xsh infra/infra.xsh --
export TMPDIR

.PHONY: help setup check lint test test-ci clean infra-login infra-plan infra-apply infra-output

help:
	@printf '%s\n' \
	  'make setup         install the pinned toolchain into .tools/bin' \
	  'make check         everything lint and test do' \
	  'make lint          type-check the XSH code and check the OpenTofu formatting' \
	  'make test          type-check and run the offline tests' \
	  'make test-ci       run make test without a network, on a Linux CI runner' \
	  'make clean         remove the toolchain links; make setup restores them' \
	  'make infra-login   sign in to Google Cloud with the personal account' \
	  'make infra-plan    preview infrastructure changes and save the plan; changes nothing' \
	  'make infra-apply   show the saved plan, ask, then apply exactly that' \
	  'make infra-output  print the recorded addresses'

$(TMPDIR) $(TEST_TMPDIR):
	@mkdir -p "$@"

setup: | $(TMPDIR)
	@$(BUILDLIB) tools/setup.xsh

check lint test: TMPDIR := $(TEST_TMPDIR)
check lint test: | $(TMPDIR) $(TEST_TMPDIR)
	@$(BUILDLIB) tools/tasks.xsh run $@

# Hosted runners let only root create a network namespace.
test-ci:
	@sudo --preserve-env unshare --net -- sudo --preserve-env --user "$$(id -un)" $(MAKE) test

clean:
	@rm -rf .tools

.tools/bin/xsh:
	@echo 'run: make setup' >&2; exit 1

infra-login infra-plan infra-apply infra-output: | .tools/bin/xsh
	@$(INFRA) $(@:infra-%=%)
