#!/usr/bin/env bash
set -euo pipefail

# ──────────────────────────────────────────────
# Braintrust + Langflow Quick Start
#
# One-command setup: installs deps, loads env,
# and starts Langflow with Braintrust tracing.
# ──────────────────────────────────────────────

VENV_DIR=".venv"

# 1. Create virtual environment if needed
if [ ! -d "$VENV_DIR" ]; then
  echo "Creating virtual environment..."
  uv venv "$VENV_DIR"
fi

source "$VENV_DIR/bin/activate"

# 2. Install dependencies
echo "Installing dependencies..."
uv pip install -r requirements.txt

# 3. Check for .env
if [ ! -f .env ]; then
  echo "ERROR: No .env file found."
  echo "  cp .env.example .env   # then add your BRAINTRUST_API_KEY"
  exit 1
fi

# 4. Load env vars and start
set -a && source .env && set +a
python bootstrap_braintrust.py
