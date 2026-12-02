PYTHON ?= python3.12
.PHONY: setup test prepare build smoke
setup:
	$(PYTHON) -m venv .venv
	.venv/bin/python -m pip install --require-hashes -r requirements-controller.txt
	.venv/bin/python -m pip install --no-deps -e .
test:
	.venv/bin/python -m unittest discover -s tests
prepare:
	.venv/bin/python scripts/reproduce.py prepare
build:
	.venv/bin/python scripts/reproduce.py build
smoke:
	.venv/bin/python scripts/reproduce.py run --task automationbench/finance-invoice_email_extract --mock --output results/smoke
