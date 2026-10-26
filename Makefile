.DEFAULT_GOAL := apply
SHELL := /bin/bash
.SHELLFLAGS := -eu -o pipefail -c

PROJECT_ID ?= default-512823
SSH_KEY ?= $(HOME)/.ssh/boxes_gce_ed25519

export TF_VAR_project_id := $(PROJECT_ID)
export TF_VAR_ssh_public_key_file := $(SSH_KEY).pub

.PHONY: help install-tofu login enable-apis key setup init apply plan destroy output ssh fmt validate upgrade

help:
	@printf '%s\n' 'make          Install/update OpenTofu and apply infrastructure' \
	  'make plan     Review changes without applying' \
	  'make ssh      SSH to the VM over public IPv6' \
	  'make output   Show provisioned addresses' \
	  'make destroy  Remove managed infrastructure (confirmation required)' \
	  'make upgrade  Upgrade Google provider within the 8.x constraint' \
	  'make fmt      Format OpenTofu files' \
	  'make validate Validate configuration'

# Homebrew is intentional: boxes is administered from macOS.
install-tofu:
	@command -v brew >/dev/null || { echo 'Homebrew required: https://brew.sh/' >&2; exit 1; }
	@brew update
	@if brew list --formula opentofu >/dev/null 2>&1; then \
	  brew upgrade opentofu; \
	else \
	  brew install opentofu; \
	fi

login:
	@command -v gcloud >/dev/null || { echo 'Install gcloud: brew install --cask google-cloud-sdk' >&2; exit 1; }
	@if ! gcloud auth print-access-token >/dev/null 2>&1; then gcloud auth login; fi
	@if ! gcloud auth application-default print-access-token >/dev/null 2>&1; then \
	  gcloud auth application-default login; \
	fi
	@gcloud config set project "$(PROJECT_ID)"

enable-apis: login
	@gcloud services enable compute.googleapis.com iam.googleapis.com --project="$(PROJECT_ID)"

key:
	@mkdir -p "$(dir $(SSH_KEY))"
	@if test ! -f "$(SSH_KEY).pub"; then \
	  if test -e "$(SSH_KEY)"; then \
	    echo 'Private SSH key exists but public key is missing: $(SSH_KEY).pub' >&2; exit 1; \
	  fi; \
	  ssh-keygen -t ed25519 -N '' -f "$(SSH_KEY)" -C boxes; \
	fi

setup: install-tofu enable-apis key

init: setup
	@tofu init

apply: init
	@tofu apply

plan: init
	@tofu plan

destroy: init
	@tofu destroy

output:
	@tofu output

ssh:
	@ssh -6 -i "$(SSH_KEY)" "ubuntu@$$(tofu output -raw ipv6_address)"

fmt: install-tofu
	@tofu fmt

validate: init
	@tofu validate

upgrade: install-tofu
	@tofu init -upgrade
