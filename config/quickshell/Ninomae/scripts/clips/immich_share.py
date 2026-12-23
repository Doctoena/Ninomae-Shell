#!/usr/bin/env python3
"""Shares a recording through Immich (the screen recorder's Share link): uploads it (unless the server
already has it, matched by checksum), makes a share link to it and prints JSON: {"url": "…", "error": "…"}.
The link is the server's external domain (Administration → Settings → Server) if it has one, else the
address the shell reaches it by.

Usage: IMMICH_API_KEY=… immich_share.py <server url> <file>
  The key needs asset.upload and sharedLink.create (asset.read to find one already uploaded).
"""
import json
import os
import sys
import urllib.error

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "game-launcher"))
from immich_upload import already_there, request, upload, why


def main():
    base, path = sys.argv[1].rstrip("/"), sys.argv[2]
    key = os.environ.get("IMMICH_API_KEY", "")
    if not base or not key:
        return {"error": "Immich server or API key not set (Settings → Captures)"}
    try:
        asset = already_there(base, key, [path]).get(path) or upload(base, key, path)[0]
    except urllib.error.HTTPError as e:
        if e.code == 413:  # Cloudflare's tunnel takes 100 MB at most on its free plan
            return {"error": f"Too big for the server to take ({os.path.getsize(path) // 1_000_000} MB). Trim it first"}
        return {"error": "Upload: " + why(e)}
    except (OSError, ValueError, KeyError) as e:  # URLError is an OSError
        return {"error": "Upload: " + why(e)}
    try:
        link = request(base, key, "POST", "/shared-links", {"type": "INDIVIDUAL", "assetIds": [asset],
                                                             "allowDownload": True, "showMetadata": False})
    except urllib.error.HTTPError as e:
        if e.code == 403:
            return {"error": "Uploaded, but the API key can't make links: give it sharedLink.create in Immich"}
        return {"error": "Link: " + why(e)}
    except (OSError, ValueError, KeyError) as e:
        return {"error": "Link: " + why(e)}
    try:
        domain = (request(base, key, "GET", "/server/config") or {}).get("externalDomain") or base
    except (OSError, ValueError):
        domain = base
    return {"url": f"{domain.rstrip('/')}/share/{link['key']}", "error": ""}


if __name__ == "__main__":
    print(json.dumps(main()))
