"""Migra uploads/ desde treviix.app a R2 (S3 API). Requiere credenciales en env."""
from __future__ import annotations

import hashlib
import json
import mimetypes
import os
import sys
import urllib.request
from pathlib import Path

try:
    import boto3
    from botocore.config import Config
except ImportError:
    print("pip install boto3", file=sys.stderr)
    raise

ACCOUNT = os.environ.get("TREVIX_R2_ACCOUNT_ID", "3948520e99c253dbc07a2a7c5edde191")
BUCKET = os.environ.get("TREVIX_R2_BUCKET", "trevix-media")
LIST_SALT = "trevix-r2-list-064"
MAX_BYTES = int(os.environ.get("TREVIX_R2_MAX_BYTES", "0"))  # 0 = sin límite


def list_token() -> str:
    h = hashlib.sha256(LIST_SALT.encode()).hexdigest()
    return f"cl064-r2-list-{h}"


def manifest_url() -> str:
    return f"https://treviix.app/bin/list-uploads-manifest.php?t={list_token()}"


def s3_client():
    key = os.environ["TREVIX_R2_ACCESS_KEY_ID"]
    secret = os.environ["TREVIX_R2_SECRET_ACCESS_KEY"]
    token = os.environ.get("TREVIX_R2_SESSION_TOKEN")
    kw = dict(
        service_name="s3",
        endpoint_url=f"https://{ACCOUNT}.r2.cloudflarestorage.com",
        aws_access_key_id=key,
        aws_secret_access_key=secret,
        config=Config(signature_version="s3v4", retries={"max_attempts": 5}),
        region_name="auto",
    )
    if token:
        kw["aws_session_token"] = token
    return boto3.client(**kw)


def main() -> int:
    for v in ("TREVIX_R2_ACCESS_KEY_ID", "TREVIX_R2_SECRET_ACCESS_KEY"):
        if not os.environ.get(v):
            print(f"Falta {v}", file=sys.stderr)
            return 2

    with urllib.request.urlopen(manifest_url(), timeout=120) as r:
        doc = json.loads(r.read().decode())

    client = s3_client()
    ok = err = skip = 0
    items = doc.get("items") or []
    for i, it in enumerate(items):
        rel = (it.get("path") or "").replace("\\", "/")
        if rel in (".htaccess", ".gitkeep") or "/.gitkeep" in rel:
            skip += 1
            continue
        size = int(it.get("size_bytes") or 0)
        if MAX_BYTES and size > MAX_BYTES:
            skip += 1
            continue
        key = f"uploads/{rel}"
        url = f"https://treviix.app/{key}"
        tmp = Path(os.environ.get("TEMP", "/tmp")) / f"trevix-r2-dl-{i}"
        try:
            urllib.request.urlretrieve(url, tmp)
            ct, _ = mimetypes.guess_type(rel)
            extra = {"ContentType": ct or "application/octet-stream"}
            client.upload_file(str(tmp), BUCKET, key, ExtraArgs=extra)
            ok += 1
            if ok % 20 == 0:
                print(f"ok={ok} err={err} skip={skip}", flush=True)
        except Exception as e:
            err += 1
            print(f"ERR {key}: {e}", file=sys.stderr)
        finally:
            tmp.unlink(missing_ok=True)

    print(f"DONE ok={ok} err={err} skip={skip}")
    return 0 if err == 0 else 1


if __name__ == "__main__":
    raise SystemExit(main())