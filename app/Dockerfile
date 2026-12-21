# syntax=docker/dockerfile:1
# Multi-stage build: dependencies are installed in a builder stage so the
# final image carries no build tooling, and the app runs as a non-root user.

FROM python:3.12-slim AS builder
WORKDIR /build
COPY requirements.txt .
RUN python -m venv /opt/venv \
    && /opt/venv/bin/pip install --no-cache-dir --upgrade pip \
    && /opt/venv/bin/pip install --no-cache-dir -r requirements.txt

FROM python:3.12-slim AS runtime
ENV PATH="/opt/venv/bin:$PATH" \
    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PORT=8000

# Dedicated non-root user (matches runAsUser in the Helm chart).
RUN groupadd --gid 10001 app && useradd --uid 10001 --gid 10001 --no-create-home app

COPY --from=builder /opt/venv /opt/venv
WORKDIR /app
COPY main.py .

USER 10001
EXPOSE 8000

HEALTHCHECK --interval=30s --timeout=3s --start-period=10s --retries=3 \
    CMD python -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/healthz', timeout=2)"

CMD ["uvicorn", "main:app", "--host", "0.0.0.0", "--port", "8000"]
