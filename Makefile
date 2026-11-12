.DEFAULT_GOAL := plan
SHELL := /bin/bash
.SHELLFLAGS := -eu -o pipefail -c

PROJECT_ID ?= default-512823
SSH_KEY ?= $(HOME)/.ssh/boxes_gce_ed25519
UPGRADE ?=

# Hardcoded personal account so the work login in ~/.config/gcloud is never touched.
GCLOUD_ACCOUNT := joshua.r.li.98@gmail.com
BOXES_CLOUDSDK_CONFIG := $(HOME)/.config/gcloud-boxes
BOXES_ADC := $(BOXES_CLOUDSDK_CONFIG)/application_default_credentials.json

export CLOUDSDK_CONFIG := $(BOXES_CLOUDSDK_CONFIG)
export GOOGLE_APPLICATION_CREDENTIALS := $(BOXES_ADC)

export TF_VAR_project_id := $(PROJECT_ID)
export TF_VAR_ssh_public_key_file := $(SSH_KEY).pub

.PHONY: help plan apply output ssh destroy fmt validate upgrade install-tofu billing

help:
	@printf '%s\n' 'make          Set up everything and preview changes (applies nothing)' \
	  'make apply    Set up everything and apply changes (confirmation required)' \
	  'make plan     Same as make: set up everything and preview changes' \
	  'make ssh      SSH to the VM over public IPv6' \
	  'make output   Show provisioned addresses' \
	  'make destroy  Remove managed infrastructure (confirmation required)' \
	  'make fmt      Format OpenTofu files' \
	  'make validate Validate configuration' \
	  'make upgrade  Install newest Homebrew OpenTofu and newest compatible 8.x Google provider' \
	  '' \
	  'Options: make PROJECT_ID=other-project | make UPGRADE=1 [apply|plan]'

# Safe default: full idempotent setup, then a read-only plan.
plan: _init
	@tofu fmt
	@tofu validate
	@tofu plan -input=false

# Same setup as plan, then an interactive apply.
apply: _init
	@tofu fmt
	@tofu validate
	@tofu apply

output: _init
	@tofu output

ssh: _init
	@ssh -6 -i "$(SSH_KEY)" "ubuntu@$$(tofu output -raw ipv6_address)"

destroy: _init
	@tofu destroy

fmt: _tofu
	@tofu fmt

validate: _init
	@tofu validate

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

upgrade: install-tofu _apis _key
	@tofu init -upgrade -input=false

.PHONY: _tofu _auth _apis _key _init

# Install OpenTofu if missing. Never upgrades an existing install;
# run with UPGRADE=1 to opt in to the newest compatible provider/modules.
_tofu:
	@if command -v tofu >/dev/null 2>&1; then exit 0; fi; \
	if test "$$(uname)" = Darwin; then \
	  command -v brew >/dev/null || { echo 'Homebrew required: https://brew.sh/' >&2; exit 1; }; \
	  brew install opentofu; \
	else \
	  echo 'OpenTofu is not installed. Install it first: https://opentofu.org/docs/intro/install/' >&2; exit 1; \
	fi

_auth: _tofu
	@command -v gcloud >/dev/null || { echo 'Install gcloud: brew install --cask google-cloud-sdk' >&2; exit 1; }
	@mkdir -p "$(BOXES_CLOUDSDK_CONFIG)"
	@if ! gcloud auth print-access-token --account="$(GCLOUD_ACCOUNT)" >/dev/null 2>&1; then gcloud auth login "$(GCLOUD_ACCOUNT)"; fi
	@gcloud config set account "$(GCLOUD_ACCOUNT)"
	@gcloud config set project "$(PROJECT_ID)"
	@if ! gcloud auth application-default print-access-token >/dev/null 2>&1; then \
	  gcloud auth application-default login "$(GCLOUD_ACCOUNT)"; \
	fi
	@gcloud auth application-default set-quota-project "$(PROJECT_ID)" >/dev/null 2>&1 || true

billing: _auth
	@if test "$$(gcloud billing projects describe "$(PROJECT_ID)" --account="$(GCLOUD_ACCOUNT)" --format='value(billingEnabled)')" = True; then \
	  echo "Billing already enabled for $(PROJECT_ID)"; \
	else \
	  account=$$(gcloud billing accounts list --filter='open=true' --format='value(name)' --account="$(GCLOUD_ACCOUNT)"); \
	  count=$$(printf '%s\n' "$$account" | grep -c . || true); \
	  test "$$count" -eq 1 || { \
	    if test "$$count" -eq 0; then \
	      echo "No OPEN billing accounts: create one at https://console.cloud.google.com/billing/create (needs a payment profile; gcloud cannot do this step), then rerun make billing." >&2; \
	    else \
	      echo "Found $$count OPEN billing accounts: refusing to guess. Link one by hand with: gcloud billing projects link $(PROJECT_ID) --billing-account=ACCOUNT_ID" >&2; \
	    fi; \
	    exit 1; \
	  }; \
	  gcloud billing projects link "$(PROJECT_ID)" --billing-account="$$account" --account="$(GCLOUD_ACCOUNT)"; \
	fi

_apis: billing
	@gcloud services enable compute.googleapis.com iam.googleapis.com --project="$(PROJECT_ID)" --account="$(GCLOUD_ACCOUNT)" || { \
	  echo "Enabling APIs failed: billing may not be linked to $(PROJECT_ID)." >&2; \
	  echo "Run 'make billing' (create an account first at https://console.cloud.google.com/billing/create if you have none), then rerun." >&2; \
	  exit 1; \
	}

_key:
	@mkdir -p "$(dir $(SSH_KEY))"
	@if test ! -f "$(SSH_KEY).pub"; then \
	  if test -e "$(SSH_KEY)"; then \
	    echo 'Private SSH key exists but public key is missing: $(SSH_KEY).pub' >&2; exit 1; \
	  fi; \
	  ssh-keygen -t ed25519 -N '' -f "$(SSH_KEY)" -C boxes; \
	fi

_init: _tofu _apis _key
	@tofu init -input=false $(if $(UPGRADE),-upgrade)
