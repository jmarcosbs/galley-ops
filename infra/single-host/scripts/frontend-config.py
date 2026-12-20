"""Fetch public branding from Secrets Manager and pass only approved keys to Docker."""
import json
import os
import subprocess
import sys
from pathlib import Path

KEYS = (
    "NEXT_PUBLIC_BRAND_NAME", "NEXT_PUBLIC_BRAND_SHORT_NAME",
    "NEXT_PUBLIC_BRAND_DESCRIPTOR", "NEXT_PUBLIC_BRAND_BADGE_LABEL",
    "NEXT_PUBLIC_BRAND_CATEGORY_LABEL", "NEXT_PUBLIC_BRAND_TAGLINE",
    "NEXT_PUBLIC_PWA_NAME", "NEXT_PUBLIC_PWA_SHORT_NAME", "NEXT_PUBLIC_PWA_DESCRIPTION",
)


def public_config(value):
    if not isinstance(value, dict):
        raise ValueError("Frontend secret must be a JSON object")
    if set(value) - set(KEYS):
        raise ValueError("Frontend secret contains unapproved keys")
    if any(not isinstance(v, str) or "\x00" in v for v in value.values()):
        raise ValueError("Frontend settings must be strings without NUL")
    return value


def main():
    action, filename = sys.argv[1:]
    path = Path(filename)
    if action == "fetch":
        result = subprocess.run(
            ["aws", "secretsmanager", "get-secret-value", "--secret-id",
             os.environ.get("FRONTEND_SECRET_NAME", "galley-ops-front-envs"),
             "--query", "SecretString", "--output", "text"],
            capture_output=True, text=True, check=True,
        )
        payload = json.loads(result.stdout)
        config = public_config(payload["frontend"] if "frontend" in payload else payload)
        fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        with os.fdopen(fd, "w") as output:
            json.dump(config, output, sort_keys=True)
    elif action == "build":
        config = public_config(json.loads(path.read_text()))
        env = dict(os.environ, **{key: config.get(key, "") for key in KEYS})
        args = ["docker", "build", "-f", "infra/single-host/frontend.Dockerfile",
                "--build-arg", "NEXT_PUBLIC_API_BASE_URL",
                "--build-arg", "NEXT_PUBLIC_WS_BASE_URL"]
        for key in KEYS:
            args.extend(["--build-arg", key])
        args.extend(["-t", f"{env['FRONTEND_REPOSITORY']}:{env['RELEASE_SHA']}", "app"])
        subprocess.run(args, env=env, check=True)
    else:
        raise ValueError("Unknown action")


if __name__ == "__main__":
    try:
        main()
    except (ValueError, OSError, KeyError, subprocess.CalledProcessError):
        sys.exit("Frontend configuration or build failed; check secret format and permissions.")
