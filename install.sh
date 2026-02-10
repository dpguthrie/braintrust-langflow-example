#!/usr/bin/env bash
set -euo pipefail

# ──────────────────────────────────────────────────────────────────
# Install Braintrust tracing into Langflow
#
# Patches the installed Langflow package to add native Braintrust
# tracing. After running this, just set BRAINTRUST_API_KEY and use
# `langflow run` as normal -- identical to LangSmith, Langfuse, etc.
#
# Usage:
#   ./install.sh          # install the patch
#   ./install.sh --undo   # revert the patch
# ──────────────────────────────────────────────────────────────────

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TRACER_SOURCE="$SCRIPT_DIR/upstream/braintrust.py"

# Find Langflow's tracing directory
TRACING_DIR=$(python3 -c "
import langflow.services.tracing
print(langflow.services.tracing.__path__[0])
" 2>/dev/null) || {
  echo "ERROR: Langflow is not installed in the current Python environment."
  echo "  pip install langflow"
  exit 1
}

SERVICE_PY="$TRACING_DIR/service.py"
TRACER_DEST="$TRACING_DIR/braintrust.py"

# ── Undo mode ──────────────────────────────────────────────────

if [[ "${1:-}" == "--undo" ]]; then
  echo "Reverting Braintrust tracing patch..."

  if [ -f "$TRACER_DEST" ]; then
    rm "$TRACER_DEST"
    echo "  Removed braintrust.py"
  fi

  if [ -f "${SERVICE_PY}.bak" ]; then
    mv "${SERVICE_PY}.bak" "$SERVICE_PY"
    echo "  Restored service.py from backup"
  fi

  echo "Done. Braintrust tracing removed."
  exit 0
fi

# ── Install mode ───────────────────────────────────────────────

echo "Installing Braintrust tracing into Langflow..."
echo "  Target: $TRACING_DIR"

# 1. Copy the tracer file
cp "$TRACER_SOURCE" "$TRACER_DEST"
echo "  Copied braintrust.py"

# 2. Patch service.py
if grep -q "_get_braintrust_tracer" "$SERVICE_PY"; then
  echo "  service.py already patched -- skipping."
else
  cp "$SERVICE_PY" "${SERVICE_PY}.bak"

  python3 - "$SERVICE_PY" << 'EOF'
import sys

path = sys.argv[1]
with open(path) as f:
    content = f.read()

# 1. Add the lazy import function after _get_traceloop_tracer
content = content.replace(
    "def _get_traceloop_tracer():\n"
    "    from langflow.services.tracing.traceloop import TraceloopTracer\n"
    "\n"
    "    return TraceloopTracer\n",

    "def _get_traceloop_tracer():\n"
    "    from langflow.services.tracing.traceloop import TraceloopTracer\n"
    "\n"
    "    return TraceloopTracer\n"
    "\n"
    "\n"
    "def _get_braintrust_tracer():\n"
    "    from langflow.services.tracing.braintrust import BraintrustTracer\n"
    "\n"
    "    return BraintrustTracer\n"
)

# 2. Add the _initialize method before start_tracers
content = content.replace(
    "    async def start_tracers(",

    "    def _initialize_braintrust_tracer(self, trace_context: TraceContext) -> None:\n"
    "        if self.deactivated:\n"
    "            return\n"
    "        braintrust_tracer = _get_braintrust_tracer()\n"
    '        trace_context.tracers["braintrust"] = braintrust_tracer(\n'
    "            trace_name=trace_context.run_name,\n"
    '            trace_type="chain",\n'
    "            project_name=trace_context.project_name,\n"
    "            trace_id=trace_context.run_id,\n"
    "        )\n"
    "\n"
    "    async def start_tracers("
)

# 3. Add the call inside start_tracers
content = content.replace(
    "            self._initialize_traceloop_tracer(trace_context)\n"
    "        except",

    "            self._initialize_traceloop_tracer(trace_context)\n"
    "            self._initialize_braintrust_tracer(trace_context)\n"
    "        except"
)

with open(path, "w") as f:
    f.write(content)

print("  Patched service.py")
EOF

fi

# 3. Verify
echo ""
echo "Verifying..."
python3 -c "from langflow.services.tracing.braintrust import BraintrustTracer; print('  BraintrustTracer: OK')"
python3 -c "
with open('$SERVICE_PY') as f:
    c = f.read()
assert '_initialize_braintrust_tracer' in c and '_get_braintrust_tracer' in c
print('  service.py patch: OK')
"

echo ""
echo "Braintrust tracing installed successfully."
echo ""
echo "Usage:"
echo "  1. Set BRAINTRUST_API_KEY in your .env file"
echo "  2. Run: langflow run --env-file .env"
echo "  3. Check your Braintrust dashboard for traces"
echo ""
echo "To uninstall: ./install.sh --undo"
