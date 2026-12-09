SHELL := /bin/bash
.DEFAULT_GOAL := help

VENV := .venv
BIN := $(CURDIR)/$(VENV)/bin

# Use the venv tools and keep every ansible/molecule cache inside the repo.
export PATH := $(BIN):$(PATH)
export VIRTUAL_ENV := $(CURDIR)/$(VENV)
export ANSIBLE_HOME := $(CURDIR)/.ansible
export MOLECULE_DISTRO ?= debian12

SCENARIOS := base users_ssh firewall node_exporter default
SCENARIO ?= default

.PHONY: help venv deps lint test test-one converge check destroy clean

help: ## Show targets
	@grep -E '^[a-z-]+:.*## ' $(MAKEFILE_LIST) | awk -F':.*## ' '{printf "  %-10s %s\n", $$1, $$2}'

$(BIN)/activate: requirements.txt
	python3 -m venv $(VENV)
	$(BIN)/pip install --quiet --upgrade pip
	$(BIN)/pip install --quiet -r requirements.txt
	touch $@

venv: $(BIN)/activate ## Create the virtualenv with the pinned tools

deps: venv ## Install the pinned collections into ./collections
	ansible-galaxy collection install -r requirements.yml -p collections

lint: deps ## Run yamllint and ansible-lint
	yamllint .
	ansible-lint

test: deps ## Run every molecule scenario on MOLECULE_DISTRO (debian12 or ubuntu2404)
	@set -e; for s in $(SCENARIOS); do \
		echo "== molecule test -s $$s ($(MOLECULE_DISTRO))"; \
		molecule test -s $$s; \
	done

test-one: deps ## Run one scenario: make test-one SCENARIO=firewall
	molecule test -s $(SCENARIO)

converge: deps ## Create and converge the default scenario, leave it running
	molecule converge -s default

check: deps ## Run site.yml with --check --diff against the default scenario instance
	molecule check -s default

destroy: ## Destroy the instances of every scenario
	@for s in $(SCENARIOS); do molecule destroy -s $$s; done

clean: destroy ## Destroy instances, remove the venv, collections and caches
	rm -rf $(VENV) collections .ansible
