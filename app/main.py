"""Demo API used to show a production-style EKS deployment.

Deliberately small: the point of this portfolio project is the platform
around the app (container, Kubernetes, Terraform, CI/CD), not the app itself.
Configuration comes from environment variables so the same image runs
locally, in staging and in production.
"""

import os
import socket
import time

from fastapi import FastAPI

STARTED_AT = time.time()

APP_NAME = os.getenv("APP_NAME", "demo-api")
APP_ENV = os.getenv("APP_ENV", "local")
APP_VERSION = os.getenv("APP_VERSION", "dev")
GREETING = os.getenv("GREETING", "Hello from the demo API")

app = FastAPI(title=APP_NAME, version=APP_VERSION)


@app.get("/")
def root() -> dict:
    return {"message": GREETING, "service": APP_NAME, "environment": APP_ENV}


@app.get("/healthz")
def healthz() -> dict:
    """Liveness probe target: is the process up at all?"""
    return {"status": "ok"}


@app.get("/readyz")
def readyz() -> dict:
    """Readiness probe target: should this pod receive traffic?

    A real service would also check its dependencies here (database,
    cache, downstream APIs) and return 503 until they are reachable.
    """
    return {"status": "ready"}


@app.get("/api/info")
def info() -> dict:
    """Useful for verifying which pod/version answered behind the ALB."""
    return {
        "service": APP_NAME,
        "environment": APP_ENV,
        "version": APP_VERSION,
        "hostname": socket.gethostname(),
        "uptime_seconds": round(time.time() - STARTED_AT, 1),
    }
