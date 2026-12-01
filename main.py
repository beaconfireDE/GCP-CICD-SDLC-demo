"""A tiny HTTP function for the CI/CD live demo (Cloud Run functions, Python).

Change MESSAGE in VS Code, open a PR, merge it,
and watch GitHub Actions deploy the new text to Google Cloud.
"""
import os

import functions_framework

# >>> Edit this line during the live demo <<<
# MESSAGE = "Sales API v2: hello from Cloud Run functions"
MESSAGE = "Hello"


@functions_framework.http
def sales_api(request):
    """Entry point: Google Cloud calls this function for every HTTP request."""
    if request.path == "/health":
        return {"status": "ok"}
    return {
        "message": MESSAGE,
        "env": os.getenv("APP_ENV", "local"),         # set per environment by the deploy
        "commit": os.getenv("GIT_SHA", "local")[:7],  # which commit is running
    }

# Local run: functions-framework --target sales_api --debug  -> http://localhost:8080
