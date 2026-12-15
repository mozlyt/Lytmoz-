#!/usr/bin/env python3
"""Archive every current object in Supabase Storage without exposing credentials."""
import argparse
import hashlib
import json
import os
import pathlib
import sys
import tarfile
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request

PAGE_SIZE = 100


def request(url, key, method="GET", body=None, content_type=None, extra=None):
    headers = {"apikey": key, "Authorization": "Bearer " + key}
    if body is not None:
        headers["Content-Type"] = content_type or "application/json"
    if extra:
        headers.update(extra)
    data = body
    for attempt in range(4):
        try:
            req = urllib.request.Request(url, data=data, headers=headers, method=method)
            with urllib.request.urlopen(req, timeout=90) as response:
                return response.read(), dict(response.headers)
        except urllib.error.HTTPError as exc:
            detail = exc.read(500).decode("utf-8", "replace")
            if exc.code in (429, 500, 502, 503, 504) and attempt < 3:
                time.sleep(2 ** attempt)
                continue
            raise RuntimeError(f"Storage API returned HTTP {exc.code}: {detail}") from exc
        except (urllib.error.URLError, TimeoutError) as exc:
            if attempt == 3:
                raise RuntimeError("Storage API request failed after retries.") from exc
            time.sleep(2 ** attempt)
    raise RuntimeError("Storage API request failed.")


def api_url(base, suffix):
    return base.rstrip("/") + "/storage/v1/" + suffix.lstrip("/")


def list_objects(base, key, bucket, prefix):
    offset = 0
    while True:
        payload = json.dumps({
            "prefix": prefix, "limit": PAGE_SIZE, "offset": offset,
            "sortBy": {"column": "name", "order": "asc"}
        }).encode()
        raw, _ = request(api_url(base, "object/list/" + urllib.parse.quote(bucket, safe="")),
                         key, "POST", payload)
        rows = json.loads(raw)
        if not isinstance(rows, list):
            raise RuntimeError("Storage object listing returned an unexpected response.")
        for row in rows:
            yield row
        if len(rows) < PAGE_SIZE:
            break
        offset += len(rows)


def walk_bucket(base, key, bucket, prefix="", seen=None):
    seen = seen if seen is not None else set()
    for item in list_objects(base, key, bucket, prefix):
        name = item.get("name")
        if not isinstance(name, str) or not name or name in (".", ".."):
            raise RuntimeError("Storage returned an invalid object path.")
        path = (prefix + "/" + name).strip("/")
        if item.get("id") is None:
            if path not in seen:
                seen.add(path)
                yield from walk_bucket(base, key, bucket, path, seen)
        else:
            yield path, item


def archive(args):
    base, key = os.environ["SUPABASE_URL"], os.environ["SUPABASE_SERVICE_ROLE_KEY"]
    raw, _ = request(api_url(base, "bucket"), key)
    buckets = json.loads(raw)
    if not isinstance(buckets, list):
        raise RuntimeError("Storage bucket listing returned an unexpected response.")
    stamp = time.strftime("%Y-%m-%dT%H-%M-%SZ", time.gmtime())
    out = pathlib.Path(args.out).resolve()
    out.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="storage-archive-") as temp:
        root = pathlib.Path(temp)
        manifest = {"format": 1, "project": args.name, "created_at": stamp, "buckets": []}
        total = 0
        for bucket in buckets:
            bucket_id = bucket.get("id")
            if not isinstance(bucket_id, str) or not bucket_id:
                raise RuntimeError("Storage returned a bucket without a valid ID.")
            entry = {k: bucket.get(k) for k in
                     ("id", "name", "public", "file_size_limit", "allowed_mime_types")}
            entry["objects"] = []
            bucket_dir = root / "objects" / bucket_id
            for path, metadata in walk_bucket(base, key, bucket_id):
                safe = pathlib.PurePosixPath(path)
                if safe.is_absolute() or ".." in safe.parts:
                    raise RuntimeError("Storage returned an unsafe object path.")
                encoded = urllib.parse.quote(path, safe="/")
                data, headers = request(api_url(base, "object/" +
                    urllib.parse.quote(bucket_id, safe="") + "/" + encoded), key)
                target = bucket_dir.joinpath(*safe.parts)
                target.parent.mkdir(parents=True, exist_ok=True)
                target.write_bytes(data)
                digest = hashlib.sha256(data).hexdigest()
                entry["objects"].append({
                    "path": path, "size": len(data), "sha256": digest,
                    "content_type": headers.get("Content-Type") or
                        (metadata.get("metadata") or {}).get("mimetype") or "application/octet-stream",
                    "cache_control": headers.get("Cache-Control", "max-age=3600"),
                    "metadata": metadata.get("metadata") or {}
                })
                total += len(data)
            manifest["buckets"].append(entry)
        manifest["object_count"] = sum(len(b["objects"]) for b in manifest["buckets"])
        manifest["total_bytes"] = total
        (root / "manifest.json").write_text(json.dumps(manifest, indent=2, sort_keys=True) + "\n")
        plain = out / f"{args.name}-storage-{stamp}.tar.gz"
        with tarfile.open(plain, "w:gz") as tar:
            tar.add(root / "manifest.json", arcname="manifest.json")
            if (root / "objects").exists():
                tar.add(root / "objects", arcname="objects")
        encrypted = pathlib.Path(str(plain) + ".gpg")
        import subprocess
        subprocess.run([
            "gpg", "--batch", "--yes", "--quiet", "--pinentry-mode", "loopback",
            "--passphrase-fd", "0", "--symmetric", "--cipher-algo", "AES256",
            "-o", str(encrypted), str(plain)
        ], input=os.environ["BACKUP_PASSPHRASE"].encode(), check=True)
        plain.unlink()
        checksum = hashlib.sha256(encrypted.read_bytes()).hexdigest()
        (out / (encrypted.name + ".sha256")).write_text(
            f"{checksum}  {encrypted.name}\n")
        print(f"Storage archive created: {manifest['object_count']} objects, {total} bytes.")
        print(f"Encrypted package: {encrypted.name}")


def restore(args):
    base, key = os.environ["SUPABASE_URL"], os.environ["SUPABASE_SERVICE_ROLE_KEY"]
    source = pathlib.Path(args.archive).resolve()
    if not source.is_file():
        raise RuntimeError("Archive file does not exist.")
    import subprocess
    with tempfile.TemporaryDirectory(prefix="storage-restore-") as temp:
        unpack = pathlib.Path(temp)
        subprocess.run([
            "gpg", "--batch", "--quiet", "--pinentry-mode", "loopback",
            "--passphrase-fd", "0", "-d", str(source)
        ], input=os.environ["BACKUP_PASSPHRASE"].encode(), stdout=subprocess.PIPE, check=True)
        decrypted = subprocess.run([
            "gpg", "--batch", "--quiet", "--pinentry-mode", "loopback",
            "--passphrase-fd", "0", "-d", str(source)
        ], input=os.environ["BACKUP_PASSPHRASE"].encode(),
           stdout=subprocess.PIPE, check=True).stdout
        import io
        with tarfile.open(fileobj=io.BytesIO(decrypted), mode="r:gz") as tar:
            for member in tar.getmembers():
                target = (unpack / member.name).resolve()
                if not target.is_relative_to(unpack):
                    raise RuntimeError("Archive contains an unsafe path.")
            tar.extractall(unpack)
        manifest = json.loads((unpack / "manifest.json").read_text())
        for bucket in manifest["buckets"]:
            bucket_id = bucket["id"]
            encoded_bucket = urllib.parse.quote(bucket_id, safe="")
            bucket_url = api_url(base, "bucket/" + encoded_bucket)
            try:
                request(base, key, "GET")  # validate connectivity before writes
                request(bucket_url, key, "GET")
            except RuntimeError as exc:
                if "HTTP 404" not in str(exc):
                    raise
                body = json.dumps({
                    "id": bucket_id, "name": bucket["name"],
                    "public": bool(bucket.get("public", False)),
                    "file_size_limit": bucket.get("file_size_limit"),
                    "allowed_mime_types": bucket.get("allowed_mime_types")
                }).encode()
                request(api_url(base, "bucket"), key, "POST", body)
            for obj in bucket["objects"]:
                local = unpack / "objects" / bucket_id
                for part in pathlib.PurePosixPath(obj["path"]).parts:
                    local = local / part
                data = local.read_bytes()
                if hashlib.sha256(data).hexdigest() != obj["sha256"]:
                    raise RuntimeError("Checksum mismatch for archived object: " + obj["path"])
                path = urllib.parse.quote(obj["path"], safe="/")
                url = api_url(base, "object/" + encoded_bucket + "/" + path)
                request(url, key, "POST", data, obj.get("content_type"),
                        {"x-upsert": "true", "Cache-Control": obj.get("cache_control", "max-age=3600")})
        print(f"Storage restore completed for {manifest['object_count']} objects.")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("mode", choices=("archive", "restore"))
    parser.add_argument("--name", choices=("lytmoz", "mozlyt"))
    parser.add_argument("--out", default=".")
    parser.add_argument("--archive")
    args = parser.parse_args()
    for name in ("SUPABASE_URL", "SUPABASE_SERVICE_ROLE_KEY", "BACKUP_PASSPHRASE"):
        if not os.environ.get(name):
            raise SystemExit("Missing required environment variable: " + name)
    if args.mode == "archive":
        if not args.name:
            parser.error("--name is required for archive mode")
        archive(args)
    else:
        if not args.archive:
            parser.error("--archive is required for restore mode")
        restore(args)


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:
        print("ERROR: " + str(exc), file=sys.stderr)
        raise SystemExit(1)
