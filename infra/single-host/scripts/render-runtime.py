"""Render private Compose env files from a Secrets Manager JSON value on stdin."""
import argparse
import json
import os
import re
from pathlib import Path

COMPOSE_KEYS = {
    "COMPOSE_PROJECT_NAME", "POSTGRES_DB", "POSTGRES_USER", "POSTGRES_PASSWORD",
    "DJANGO_SECRET_KEY", "SITE_HOST", "PUBLIC_ORIGIN", "NEXT_PUBLIC_API_BASE_URL",
    "NEXT_PUBLIC_WS_BASE_URL", "WEB_CONCURRENCY", "FAST_CONCURRENCY", "AI_CONCURRENCY",
    "POSTGRES_HOST", "POSTGRES_SSLMODE", "TS_AUTHKEY", "PRINTER_HTTP_PROXY", "EXTRA_ALLOWED_HOSTS", "USE_CLOUDFRONT",
}
REQUIRED = {
    "COMPOSE_PROJECT_NAME", "POSTGRES_DB", "POSTGRES_USER", "POSTGRES_PASSWORD",
    "DJANGO_SECRET_KEY", "SITE_HOST", "PUBLIC_ORIGIN", "NEXT_PUBLIC_API_BASE_URL",
    "NEXT_PUBLIC_WS_BASE_URL",
}


def dotenv(values):
    lines = []
    for key, value in sorted(values.items()):
        if not re.fullmatch(r"[A-Z][A-Z0-9_]*", key) or not isinstance(value, str):
            raise ValueError("Runtime keys must be uppercase names and values must be strings")
        if "\x00" in value:
            raise ValueError(f"NUL is not valid in an environment value: {key}")
        # JSON quoting preserves multiline PEM, Unicode, backslashes and quotes.
        # Escape Compose interpolation independently of JSON string escaping.
        encoded = json.dumps(value, ensure_ascii=False).replace("$", "$$")
        lines.append(f"{key}={encoded}\n")
    return "".join(lines)


def resolve_sources(payload, fetch):
    """Fetch existing secret values at deploy time instead of copying stale credentials."""
    resolved = {key: dict(payload.get(key, {})) for key in ("compose", "service")}
    for source in payload.get("sources", []):
        section = source["section"]
        if section not in resolved:
            raise ValueError("Invalid secret destination")
        value = fetch(source["id"])
        if source.get("all"):
            values = json.loads(value)
            resolved[section].update({k.upper() if source.get("uppercase") else k: str(v) for k, v in values.items()})
        else:
            if "json_key" in source:
                value = str(json.loads(value)[source["json_key"]])
            resolved[section][source["key"]] = value
    return resolved


def fetch_secret(secret_id):
    import subprocess
    result = subprocess.run(["aws", "secretsmanager", "get-secret-value", "--secret-id", secret_id,
                             "--query", "SecretString", "--output", "text"], capture_output=True, text=True)
    if result.returncode:
        raise ValueError("Unable to read a referenced secret")
    return result.stdout.rstrip("\n")


def render(payload, directory, service_image, frontend_image):
    compose = payload.get("compose", {})
    service = payload.get("service", {})
    if not isinstance(compose, dict) or not isinstance(service, dict):
        raise ValueError("Runtime JSON requires compose and service objects")
    if set(compose) - COMPOSE_KEYS:
        raise ValueError("Unsupported Compose runtime keys")
    if any(not compose.get(key) for key in REQUIRED):
        raise ValueError("Missing required Compose runtime settings")
    expected = json.loads((directory / "build-origins.json").read_text())
    for key in ("NEXT_PUBLIC_API_BASE_URL", "NEXT_PUBLIC_WS_BASE_URL"):
        if compose[key] != expected[key]:
            raise ValueError(f"Build/runtime mismatch for {key}; rebuild the frontend")
    compose = dict(compose, SERVICE_IMAGE=service_image, FRONTEND_IMAGE=frontend_image)
    env = dotenv(compose)
    integration_env = dotenv(service)
    os.umask(0o077)
    (directory / ".env").write_text(env)
    (directory / "service.env").write_text(integration_env)
    os.chmod(directory / ".env", 0o600)
    os.chmod(directory / "service.env", 0o600)


if __name__ == "__main__":
    import sys
    parser = argparse.ArgumentParser()
    parser.add_argument("directory", type=Path)
    parser.add_argument("service_image")
    parser.add_argument("frontend_image")
    args = parser.parse_args()
    try:
        render(resolve_sources(json.load(sys.stdin), fetch_secret), args.directory, args.service_image, args.frontend_image)
    except (ValueError, OSError, KeyError, TypeError, AttributeError):
        # Do not print payloads, parsed values or JSON decoding exceptions.
        sys.exit("Runtime configuration is invalid or differs from the frontend build; deployment aborted.")
