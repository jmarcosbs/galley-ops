#!/usr/bin/env python3
"""Build and publish the public Astro landing using the runtime secret's landing section."""
import argparse
import json
import os
import subprocess
from pathlib import Path

parser = argparse.ArgumentParser()
parser.add_argument("--secret-id", required=True)
parser.add_argument("--bucket", required=True)
parser.add_argument("--region", default="us-east-2")
args = parser.parse_args()
root = Path(__file__).resolve().parents[3]
landing = root / "landing"
secret = subprocess.run(
    ["aws", "secretsmanager", "get-secret-value", "--region", args.region,
     "--secret-id", args.secret_id, "--query", "SecretString", "--output", "text"],
    check=True, capture_output=True, text=True,
)
config = json.loads(secret.stdout).get("landing", {})
allowed = lambda key: key in ("PUBLIC_SITE_URL", "PUBLIC_MENU_API") or key.startswith(("PUBLIC_BRAND_", "PUBLIC_MENU_"))
if not config.get("PUBLIC_SITE_URL") or not config.get("PUBLIC_MENU_API"):
    raise SystemExit("Missing landing URL configuration")
if any(not allowed(k) or not isinstance(v, str) for k, v in config.items()):
    raise SystemExit("Invalid public landing configuration")
env = dict(os.environ, **config)
subprocess.run(["npm", "ci", "--no-audit", "--no-fund"], cwd=landing, check=True)
subprocess.run(["npm", "run", "build"], cwd=landing, env=env, check=True)
subprocess.run(
    ["aws", "s3", "sync", str(landing / "dist"), "s3://" + args.bucket,
     "--region", args.region, "--only-show-errors"],
    check=True,
)
print("Landing published")
