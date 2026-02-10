"""Bootstrap script to enable Braintrust tracing in Langflow.

Usage:
    python bootstrap_braintrust.py

This script:
1. Creates the Langflow FastAPI app
2. Adds ASGI middleware that sets the Braintrust callback for every request
3. Runs uvicorn in-process so the callback is active for all requests

Why middleware?
  braintrust-langchain uses a Python ContextVar + LangChain's register_configure_hook
  to inject the BraintrustCallbackHandler into every LangChain run. The ContextVar must
  be set in the same async context that handles the request. ASGI middleware wraps each
  request, ensuring the ContextVar is set in the correct context.

Why not just use `langflow run`?
  On macOS/Linux, Langflow's CLI spawns a separate Gunicorn worker process.
  State set in the parent process is lost in the child. Running uvicorn directly
  in the same process avoids this.
"""

import os
import sys


def main():
    api_key = os.environ.get("BRAINTRUST_API_KEY")
    if not api_key:
        print("ERROR: BRAINTRUST_API_KEY environment variable is not set.")
        print("  export BRAINTRUST_API_KEY=sk-your-key-here")
        sys.exit(1)

    project = os.environ.get("BRAINTRUST_PROJECT", "Langflow")
    host = os.environ.get("LANGFLOW_HOST", "127.0.0.1")
    port = int(os.environ.get("LANGFLOW_PORT", "7860"))

    # 1. Create the Langflow app
    print("Creating Langflow app...")
    from langflow.main import setup_app

    app = setup_app(backend_only=False)

    # 2. Initialize Braintrust and create the handler
    from braintrust import init_logger
    from braintrust_langchain import BraintrustCallbackHandler, set_global_handler

    logger = init_logger(project=project)
    handler = BraintrustCallbackHandler(logger=logger)
    print(f"Braintrust logger initialized (project={project!r})")

    # 3. Add middleware that sets the ContextVar on every request.
    #    This ensures register_configure_hook picks up the handler
    #    in the same async context where LangChain runs.
    from starlette.middleware.base import BaseHTTPMiddleware
    from starlette.requests import Request

    class BraintrustMiddleware(BaseHTTPMiddleware):
        async def dispatch(self, request: Request, call_next):
            set_global_handler(handler)
            response = await call_next(request)
            return response

    app.add_middleware(BraintrustMiddleware)
    print("BraintrustCallbackHandler registered via middleware")

    # 4. Run uvicorn in-process
    import uvicorn

    print(f"\nStarting Langflow at http://{host}:{port}")
    print("Run a flow, then check your Braintrust dashboard for traces.\n")
    uvicorn.run(app, host=host, port=port, log_level="info")


if __name__ == "__main__":
    main()
