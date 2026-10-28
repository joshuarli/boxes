.DEFAULT_GOAL := plan
SHELL := /bin/bash
.SHELLFLAGS := -eu -o pipefail -c

PROJECT_ID ?= default-512823
SSH_KEY ?= $(HOME)/.ssh/boxes_gce_ed25519

# Hardcoded personal account so the work login in ~/.config/gcloud is never touched.
GCLOUD_ACCOUNT := joshua.r.li.98@gmail.com
BOXES_CLOUDSDK_CONFIG := $(HOME)/.config/gcloud-boxes
BOXES_ADC := $(BOXES_CLOUDSDK_CONFIG)/application_default_credentials.json

export CLOUDSDK_CONFIG := $(BOXES_CLOUDSDK_CONFIG)
export GOOGLE_APPLICATION_CREDENTIALS := $(BOXES_ADC)

export TF_VAR_project_id := $(PROJECT_ID)
export TF_VAR_ssh_public_key_file := $(SSH_KEY).pub

.PHONY: help ensure-tofu install-tofu login enable-apis key setup init plan apply destroy output ssh fmt validate upgrade

help:
	@printf '%s\n' 'make          Ensure dependencies and preview changes (applies nothing)' \
	  'make apply    Ensure dependencies and apply changes (confirmation required)' \
	  'make plan     Same as make: ensure dependencies and preview changes' \
	  'make ssh      SSH to the VM over public IPv6' \
	  'make output   Show provisioned addresses' \
	  'make destroy  Remove managed infrastructure (confirmation required)' \
	  'make upgrade  Install the newest Homebrew OpenTofu and newest compatible 8.x Google provider' \
	  'make fmt      Format OpenTofu files' \
	  'make validate Validate configuration'

# Fast and idempotent: installs only when tofu is missing, never upgrades.
# Use install-tofu or upgrade for explicit toolchain updates.
ensure-tofu:
	@if ! command -v tofu >/dev/null 2>&1; then \
	  command -v brew >/dev/null || { echo 'OpenTofu is missing: brew install opentofu' >&2; exit 1; }; \
	  brew install opentofu; \
	fi

# Explicit install/update. Kept out of the default path so plain
# make never mutates the toolchain as a side effect.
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
	@mkdir -p "$(BOXES_CLOUDSDK_CONFIG)"
	@if ! gcloud auth print-access-token --account="$(GCLOUD_ACCOUNT)" >/dev/null 2>&1; then gcloud auth login "$(GCLOUD_ACCOUNT)"; fi
	@gcloud config set account "$(GCLOUD_ACCOUNT)"
	@gcloud config set project "$(PROJECT_ID)"
	@if ! gcloud auth application-default print-access-token >/dev/null 2>&1; then \
	  gcloud auth application-default login "$(GCLOUD_ACCOUNT)"; \
	fi
	@gcloud auth application-default set-quota-project "$(PROJECT_ID)" >/dev/null 2>&1 || true

enable-apis: login
	@gcloud services enable compute.googleapis.com iam.googleapis.com --project="$(PROJECT_ID)" --account="$(GCLOUD_ACCOUNT)"

key:
	@mkdir -p "$(dir $(SSH_KEY))"
	@if test ! -f "$(SSH_KEY).pub"; then \
	  if test -e "$(SSH_KEY)"; then \
	    echo 'Private SSH key exists but public key is missing: $(SSH_KEY).pub' >&2; exit 1; \
	  fi; \
	  ssh-keygen -t ed25519 -N '' -f "$(SSH_KEY)" -C boxes; \
	fi

setup: ensure-tofu enable-apis key

init: setup
	@tofu init -input=false

# Default: converge dependencies, change nothing.
plan: init
	@tofu plan -input=false

apply: init
	@tofu apply

destroy: init
	@tofu destroy

output: init
	@tofu output

ssh: init
	@ssh -6 -i "$(SSH_KEY)" "ubuntu@$$(tofu output -raw ipv6_address)"

fmt: ensure-tofu
	@tofu fmt

validate: init
	@tofu validate

upgrade: install-tofu
	@tofu init -upgrade
