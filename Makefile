.PHONY: clean deepclean local-dirs install init-qlib-env dev constraints black isort mypy ruff toml-sort lint pre-commit test-run test build upload docs-autobuild changelog docs-gen docs-mypy docs-coverage docs
#You can modify it according to your terminal
SHELL := /bin/bash

########################################################################################
# Variables
########################################################################################

# Determine whether to invoke pipenv based on CI environment variable and the availability of pipenv.
PIPRUN := $(shell [ "$$CI" != "true" ] && command -v pipenv > /dev/null 2>&1 && echo "pipenv run")

# Prefer the checkout-local virtual environment whenever it exists.
PYTHON := $(if $(wildcard .venv/bin/python),$(CURDIR)/.venv/bin/python,$(PIPRUN) python)
PIP := $(PYTHON) -m pip
export PATH := $(CURDIR)/.venv/bin:$(PATH)

# Get the Python version in `major.minor` format, using the environment variable or the virtual environment if exists.
PYTHON_VERSION := $(shell echo $${PYTHON_VERSION:-$$($(PYTHON) -V 2>&1 | cut -d ' ' -f 2)} | cut -d '.' -f 1,2)

# Use version-specific constraints when available. Newer Python versions can
# still install with the latest dependency releases before constraints are
# generated for them.
CONSTRAINTS_TARGET := constraints/$(PYTHON_VERSION).txt
CONSTRAINTS_FILE := $(wildcard $(CONSTRAINTS_TARGET))
CONSTRAINTS_ARG := $(if $(CONSTRAINTS_FILE),-c $(CONSTRAINTS_FILE))

# Keep installation, test, and application caches inside the checkout.
LOCAL_CACHE_DIR := $(CURDIR)/.cache
export PIP_CACHE_DIR := $(LOCAL_CACHE_DIR)/pip
export TMPDIR := $(LOCAL_CACHE_DIR)/tmp
export XDG_CACHE_HOME := $(LOCAL_CACHE_DIR)/xdg
export PREFECT_HOME := $(LOCAL_CACHE_DIR)/prefect
export MPLCONFIGDIR := $(LOCAL_CACHE_DIR)/matplotlib

# Documentation target directory, will be adapted to specific folder for readthedocs.
PUBLIC_DIR := $(shell [ "$$READTHEDOCS" = "True" ] && echo "$$READTHEDOCS_OUTPUT/html" || echo "public")

# URL and Path of changelog source code.
CHANGELOG_URL := $(shell echo $${CI_PAGES_URL:-https://microsoft.github.io/rdagent}/_sources/changelog.md.txt)
CHANGELOG_PATH := docs/changelog.md

########################################################################################
# Development Environment Management
########################################################################################

local-dirs:
	mkdir -p $(PIP_CACHE_DIR) $(TMPDIR) $(XDG_CACHE_HOME) $(PREFECT_HOME) $(MPLCONFIGDIR)

# All project commands may create caches or temporary files.
install init-qlib-env dev constraints black isort mypy ruff toml-sort lint pre-commit test-run test-run-offline test test-offline build upload docs-autobuild changelog release-notes docs-gen docs-mypy docs-coverage docs: | local-dirs

# Remove common intermediate files.
clean:
	-rm -rf \
		$(LOCAL_CACHE_DIR) \
		$(PUBLIC_DIR) \
		.coverage \
		.mypy_cache \
		.pytest_cache \
		.ruff_cache \
		Pipfile* \
		coverage.xml \
		dist \
		release-notes.md
	find . -name '*.egg-info' -print0 | xargs -0 rm -rf
	find . -name '*.pyc' -print0 | xargs -0 rm -f
	find . -name '*.swp' -print0 | xargs -0 rm -f
	find . -name '.DS_Store' -print0 | xargs -0 rm -f
	find . -name '__pycache__' -print0 | xargs -0 rm -rf

# Remove pre-commit hook, virtual environment alongside itermediate files.
deepclean: clean
	if command -v pre-commit > /dev/null 2>&1; then pre-commit uninstall --hook-type pre-push; fi
	if command -v pipenv >/dev/null 2>&1 && pipenv --venv >/dev/null 2>&1; then pipenv --rm; fi

# Install the package in editable mode.
install:
	$(PIP) install --no-build-isolation -e . $(CONSTRAINTS_ARG)

# Install the package in editable mode with specific optional dependencies.
dev-%: | local-dirs
	$(PIP) install --no-build-isolation -e .[$*] $(CONSTRAINTS_ARG)

# Prepare the development environment.
# Build submodules.
# Install the pacakge in editable mode with all optional dependencies and pre-commit hook.
init-qlib-env:
	# note: You may need to install torch manually
	# todo: downgrade ruamel.yaml in pyqlib
	conda create -n qlibRDAgent python=3.8 -y
	@source $$(conda info --base)/etc/profile.d/conda.sh && conda activate qlibRDAgent && which pip && pip install pyqlib && pip install ruamel-yaml==0.17.21 && pip install torch==2.1.1 && pip install catboost==0.24.3 && conda deactivate

dev:
	$(PIP) install -U pip setuptools wheel
	$(PIP) install --no-build-isolation -e .[docs,lint,package,test] $(CONSTRAINTS_ARG)
	$(PIP) install -U kaggle
	if [ "$(CI)" != "true" ] && command -v pre-commit > /dev/null 2>&1; then pre-commit install --hook-type pre-push; fi

# Generate constraints for current Python version.
constraints: deepclean
	$(PIPRUN) --python $(PYTHON_VERSION) pip install --upgrade -e .[docs,lint,package,test]
	$(PIP) freeze --exclude-editable > $(CONSTRAINTS_TARGET)

########################################################################################
# Lint and pre-commit
########################################################################################

# Check lint with black.
black:
	$(PYTHON) -m black --check --diff . --extend-exclude "(test/scripts|test/notebook/testfiles|git_ignore_folder|web)" -l 120

# Check lint with isort.
isort:
	$(PYTHON) -m isort --check . -s git_ignore_folder -s test/scripts -s test/notebook/testfiles -s web

# Check lint with mypy.
# First deal with the core folder, and then gradually increase the scope of detection,
# and eventually realize the detection of the complete project.
mypy:
	$(PYTHON) -m mypy rdagent/core

# Check lint with ruff.
# First deal with the core folder, and then gradually increase the scope of detection,
# and eventually realize the detection of the complete project.
ruff:
	$(PIPRUN) ruff check rdagent/core --ignore FBT001,FBT002,I001,E501   # --exclude rdagent/scripts,git_ignore_folder

# Check lint with toml-sort.
toml-sort:
	$(PIPRUN) toml-sort --check pyproject.toml

# Check lint with all linters.
# Prioritize fixing isort, then black, otherwise you'll get weird and unfixable black errors.
# lint: mypy ruff
lint: mypy ruff isort black toml-sort

# Run pre-commit with autofix against all files.
pre-commit:
	pre-commit run --all-files

########################################################################################
# Auto Lint
########################################################################################

# Auto lint with black.
auto-black:
	$(PYTHON) -m black . --extend-exclude "(test/scripts|test/notebook/testfiles|git_ignore_folder|.venv|web)" -l 120

# Auto lint with isort.
auto-isort:
	$(PYTHON) -m isort . -s git_ignore_folder -s test/scripts -s test/notebook/testfiles -s .venv -s web

# Auto lint with toml-sort.
auto-toml-sort:
	$(PIPRUN) toml-sort pyproject.toml

# Auto lint with all linters.
auto-lint: auto-isort auto-black auto-toml-sort

########################################################################################
# Test
########################################################################################

# Clean and run test with coverage.
test-run:
	$(PYTHON) -m coverage erase
	$(PYTHON) -m coverage run --concurrency=multiprocessing -m pytest --ignore test/scripts
	$(PYTHON) -m coverage combine

test-run-offline:
	# some test that does not require api calling
	$(PYTHON) -m coverage erase
	$(PYTHON) -m coverage run --concurrency=multiprocessing -m pytest -m "offline" --ignore test/scripts
	$(PYTHON) -m coverage combine

# Generate coverage report for terminal and xml.
# TODO: we may have higher coverage rate if we have more test
test: test-run
	$(PYTHON) -m coverage report --fail-under 20  # 80
	$(PYTHON) -m coverage xml --fail-under 20  # 80

test-offline: test-run-offline
	$(PYTHON) -m coverage report --fail-under 20  # 80
	$(PYTHON) -m coverage xml --fail-under 20  # 80

########################################################################################
# Package
########################################################################################

# Build the package.
build:
	$(PYTHON) -m build

# Upload the package.
upload:
	$(PYTHON) -m twine upload dist/*

########################################################################################
# Documentation
########################################################################################

# Generate documentation with auto build when changes happen.
docs-autobuild:
	$(PYTHON) -m sphinx_autobuild docs $(PUBLIC_DIR) \
		--watch README.md \
		--watch rdagent

# Generate changelog from git commits.
# The -c and -s arguments should match
# If -c uses Basic (default, inherits from base class), -s optional argument: # If -c uses conventional (inherits from base class), -s optional parameter: add,fix,change,remove,merge,doc
# If -c uses conventional (inherits from base class), -s is optional: build,chore,ci,deps,doc,docs,feat,fix,perf,ref,refactor,revert,style,test,tests
# If -c uses angular (inherits from conventional), -s optional argument: build,chore,ci,deps,doc,docs,feat,fix,perf,ref,refactor,revert,style,test,tests
# NOTE(xuan.hu): Need to be run before document generation to take effect.
# $(PIPRUN) git-changelog -ETrio $(CHANGELOG_PATH) -c conventional -s build,chore,ci,docs,feat,fix,perf,refactor,revert,style,test
changelog:
	@if wget -q --spider $(CHANGELOG_URL); then \
		echo "Existing Changelog found at '$(CHANGELOG_URL)', download for incremental generation."; \
		wget -q -O $(CHANGELOG_PATH) $(CHANGELOG_URL); \
	fi
	$(PIPRUN) LATEST_TAG=$$(git tag --sort=-creatordate | head -n 1); \
	git-changelog --bump $$LATEST_TAG -Tio docs/changelog.md -c conventional -s build,chore,ci,deps,doc,docs,feat,fix,perf,ref,refactor,revert,style,test,tests

# Generate release notes from changelog.
release-notes:
	@$(PIPRUN) git-changelog --input $(CHANGELOG_PATH) --release-notes

# Build documentation only from rdagent.
docs-gen:
	$(PYTHON) -m sphinx.cmd.build -W docs $(PUBLIC_DIR)

# Generate mypy reports.
docs-mypy: docs-gen
	$(PYTHON) -m mypy rdagent test --exclude git_ignore_folder --exclude rdagent/scripts --html-report $(PUBLIC_DIR)/reports/mypy

# Generate html coverage reports with badge.
docs-coverage: test-run docs-gen
	$(PYTHON) -m coverage html -d $(PUBLIC_DIR)/reports/coverage --fail-under 80
	$(PIPRUN) bash scripts/generate-coverage-badge.sh $(PUBLIC_DIR)/_static/badges

# Generate all documentation with reports.
docs: changelog docs-gen docs-mypy docs-coverage


########################################################################################
# End
########################################################################################
