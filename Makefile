# Local-first operations for rottler.io.
#
# Every target except help, lint and fmt is scoped to one environment, a root
# under infra/envs/, selected with ENV:
#
#     make tf-plan ENV=shared-services
#     make release ENV=website
#
# There is deliberately no target that operates on "all environments" — the
# blast radius of a deploy is meant to be one explicitly named site.
#
# CI (.github/workflows/ci.yml) is a thin wrapper around these same targets, so
# that what runs in CI is what runs locally. Tool versions for both come from
# the repo-root mise.toml.

# No default ENV: the roots span two accounts, and a default would make a
# forgotten `ENV=` silently target whichever root it named. The check runs at
# parse time, so it fires before any recipe. It lists the targets that are
# exempt rather than those that need ENV, so a new target is guarded unless it
# is added here on purpose. A bare `make` runs help.
NO_ENV_TARGETS := help lint fmt
ENV_GOALS := $(filter-out $(NO_ENV_TARGETS),$(MAKECMDGOALS))
ifneq ($(ENV_GOALS),)
ifeq ($(ENV),)
$(error ENV is required, e.g. `make $(firstword $(ENV_GOALS)) ENV=website`. Environments: $(notdir $(wildcard infra/envs/*)))
endif
endif

TF_DIR := infra/envs/$(ENV)

# Recipes run in a single shell per target so that `set -a; . env.sh` can export
# AWS_PROFILE/AWS_REGION into the commands that follow it. Without .ONESHELL
# each line is its own shell and the sourced variables would be lost.
.ONESHELL:
# An absolute path, not `/usr/bin/env bash`: make execs SHELL directly rather
# than resolving it through PATH, so the env form fails with ENOENT.
SHELL := /bin/bash
.SHELLFLAGS := -eu -o pipefail -c

# Sourced by every target that talks to AWS. `set -a` exports each assignment;
# the guard keeps the Makefile usable in contexts where credentials come from
# elsewhere (CI with OIDC, an already-exported profile).
define load_env
	if [ -f $(TF_DIR)/env.sh ]; then set -a; . ./$(TF_DIR)/env.sh; set +a; fi
endef

.PHONY: help check-init check lint fmt tf-init tf-plan tf-apply build deploy release

help:
	@echo "Targets (all but help, lint and fmt need ENV=, one of: $(notdir $(wildcard infra/envs/*))):"
	@echo "  check-init  init without the state backend, so check runs credential-free"
	@echo "  check       fmt-check, validate, and tflint the Terraform"
	@echo "  lint        shellcheck the shell scripts, actionlint the workflows"
	@echo "  fmt         rewrite Terraform files to canonical format"
	@echo "  tf-init     initialise the environment's Terraform working directory"
	@echo "  tf-plan     plan into infra/envs/<env>/<env>.tfplan"
	@echo "  tf-apply    apply that saved plan file"
	@echo "  build       build the Astro site with SITE_URL from Terraform"
	@echo "  deploy      sync frontend/dist to S3 and invalidate CloudFront"
	@echo "  release     build then deploy"

# ==============================================================================
# Terraform
# ==============================================================================

# `validate` needs the provider plugins, which only `init` downloads — and a
# normal init also opens the S3 state backend, which needs AWS credentials. CI
# has none by design, so it runs this first: providers and modules, no backend.
#
# Separate from `check` rather than folded into it: a local working directory
# is usually already initialised against the real backend, and re-running init
# there on every check is slow and can trip over an expired SSO session.
# `-lockfile=readonly` makes a provider/lockfile mismatch fail loudly instead of
# being silently rewritten in CI.
check-init:
	terraform -chdir=$(TF_DIR) init -backend=false -input=false -lockfile=readonly

# Mirrors what the legacy repo's CI enforced; CI calls it after check-init.
check:
	terraform -chdir=$(TF_DIR) fmt -check -recursive ../../
	terraform -chdir=$(TF_DIR) validate
	tflint --chdir=$(TF_DIR)

fmt:
	terraform fmt -recursive infra/

# Not environment-scoped: it covers every root's env.sh at once, since linting
# has no blast radius.
lint:
	shellcheck scripts/*.sh infra/envs/*/env.sh
	actionlint

tf-init:
	$(load_env)
	terraform -chdir=$(TF_DIR) init -input=false

# Plans are always written to a file rather than applied straight from a fresh
# plan: what gets reviewed must be exactly what gets applied. Terraform will
# refuse a stale plan file if the state moved underneath it, which is the point.
tf-plan:
	$(load_env)
	terraform -chdir=$(TF_DIR) plan -input=false -out=$(ENV).tfplan

tf-apply:
	$(load_env)
	terraform -chdir=$(TF_DIR) apply -input=false $(ENV).tfplan

# ==============================================================================
# Site
# ==============================================================================

# SITE_URL comes from the environment's own Terraform output, so the sitemap,
# RSS feed, and canonical URLs in the artefact always match the host it is about
# to be published to: an environment on another host must not advertise
# rottler.io URLs.
build:
	$(load_env)
	SITE_URL=$$(terraform -chdir=$(TF_DIR) output -raw site_url) npm --prefix frontend run build

deploy:
	$(load_env)
	./scripts/deploy.sh $(ENV)

release: build deploy
