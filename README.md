# Braintrust + Langflow Integration

Add [Braintrust](https://www.braintrust.com) observability to [Langflow](https://docs.langflow.org) so that every flow execution is traced and visible in your Braintrust dashboard.

A [PR has been submitted](https://github.com/langflow-ai/langflow/pull/11677) to add native Braintrust support to Langflow. Once merged, you'll just set `BRAINTRUST_API_KEY` and run `langflow run`. Until then, this repo provides three ways to get tracing working today.

## Prerequisites

- Python 3.10-3.13
- [uv](https://docs.astral.sh/uv/) (recommended) or pip
- A [Braintrust account](https://www.braintrust.com) and API key

## Option 1: Bootstrap script (recommended)

A small Python script that starts Langflow with Braintrust tracing injected via middleware. No modifications to the installed Langflow package.

### Setup

```bash
git clone <this-repo>
cd langflow-example

uv venv .venv && source .venv/bin/activate
uv pip install -r requirements.txt

cp .env.example .env
# Edit .env -- add your BRAINTRUST_API_KEY
```

### Run

```bash
source .venv/bin/activate
set -a && source .env && set +a
python bootstrap_braintrust.py
```

Langflow starts at http://127.0.0.1:7860 with Braintrust tracing enabled.

### How it works

Langflow is built on LangChain. The bootstrap script creates the Langflow app, initializes a Braintrust logger, and registers the `BraintrustCallbackHandler` as middleware so that every request has the handler active. This uses `braintrust-langchain`'s `register_configure_hook` mechanism to inject the callback into all LangChain calls.

**Trade-off**: Uses `python bootstrap_braintrust.py` instead of `langflow run`. This is because Langflow's CLI spawns a separate Gunicorn worker process, and callbacks registered in the parent process don't carry over.

## Option 2: Patch Langflow (native tracer)

Patches the installed Langflow package to register a `BraintrustTracer` alongside the built-in tracers (LangSmith, Langfuse, etc.). After patching, you use `langflow run` as normal.

### Setup

```bash
git clone <this-repo>
cd langflow-example

uv venv .venv && source .venv/bin/activate
uv pip install -r requirements.txt

cp .env.example .env
# Edit .env -- add your BRAINTRUST_API_KEY

./install.sh
```

### Run

```bash
source .venv/bin/activate
langflow run --env-file .env
```

### Undo

```bash
./install.sh --undo
```

**Trade-off**: Modifies the installed Langflow package. The patch is reverted if you upgrade Langflow (re-run `./install.sh` after upgrading).

## Option 3: Install Langflow from the PR branch

Install Langflow directly from the fork branch that contains the native `BraintrustTracer`. This gives you the exact same experience you'll get once the PR merges -- no scripts, no patches, just `langflow run`.

### Setup

```bash
git clone --depth 1 -b feat/braintrust-tracing-integration https://github.com/dpguthrie/langflow-1.git langflow-braintrust
cd langflow-braintrust

uv venv .venv && source .venv/bin/activate
uv pip install -e "src/backend/base[all]" braintrust braintrust-langchain
```

### Configure

```bash
# Create a .env file with your keys
cat > .env << 'EOF'
BRAINTRUST_API_KEY=your-braintrust-api-key
# OPENAI_API_KEY=your-openai-key  # optional -- can also set in the Langflow UI
EOF
```

### Run

```bash
source .venv/bin/activate
langflow run --env-file .env
```

**Trade-off**: You're running Langflow from a fork rather than the official release. The fork may fall behind upstream Langflow updates.

## What gets traced

- **Component-level spans**: Every Langflow component (prompt, model, tool, retriever, etc.) with inputs, outputs, metadata, and errors.
- **LangChain-level spans** (with `braintrust-langchain`): Deeper tracing of LLM calls with token counts, model names, and time-to-first-token.

## Environment Variables

| Variable | Required | Default | Description |
|---|---|---|---|
| `BRAINTRUST_API_KEY` | Yes | -- | Your Braintrust API key |
| `BRAINTRUST_API_URL` | No | `https://api.braintrust.dev` | Braintrust API endpoint |
| `BRAINTRUST_PROJECT` | No | `Langflow` | Project name in Braintrust |

## Files

| File | Description |
|---|---|
| `bootstrap_braintrust.py` | Option 1: starts Langflow with Braintrust middleware |
| `install.sh` | Option 2: patches installed Langflow package |
| `.env.example` | Template for environment variables |
| `requirements.txt` | Dependencies |
| `upstream/braintrust.py` | The `BraintrustTracer` implementation (used by both options) |
| `upstream/service.py.patch` | Reference patch for Langflow's tracing service |
| `upstream/integrations-braintrust.mdx` | Documentation page (for the upstream PR) |
| `upstream/sidebars.js.patch` | Sidebar update (for the upstream PR) |
