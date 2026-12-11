#!/usr/bin/env python3
"""Upload the View external-systems collection and create a Postman Mock Server.

Requires POSTMAN_API_KEY in the environment (never commit it). Optional:
POSTMAN_WORKSPACE_ID to place the collection in a workspace.

    export POSTMAN_API_KEY=...
    python3 scripts/postman/create_mocks.py
"""

from __future__ import annotations

import json
import os
import sys
import urllib.error
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
COLLECTION = ROOT / "postman" / "View_External_Systems.postman_collection.json"
API = "https://api.getpostman.com"


def api_request(method: str, path: str, body: dict | None = None) -> dict:
    key = os.environ.get("POSTMAN_API_KEY", "").strip()
    if not key:
        print("Set POSTMAN_API_KEY to your Postman API key.", file=sys.stderr)
        sys.exit(1)
    data = None
    headers = {"X-API-Key": key, "Accept": "application/json"}
    if body is not None:
        data = json.dumps(body).encode("utf-8")
        headers["Content-Type"] = "application/json"
    request = urllib.request.Request(f"{API}{path}", data=data, method=method, headers=headers)
    try:
        with urllib.request.urlopen(request) as response:
            return json.loads(response.read().decode("utf-8"))
    except urllib.error.HTTPError as exc:
        detail = exc.read().decode("utf-8", errors="replace")
        print(f"Postman API error {exc.code}: {detail}", file=sys.stderr)
        sys.exit(1)


def main() -> None:
    if not COLLECTION.is_file():
        print(f"Collection not found: {COLLECTION}. Run: python3 external/build_contracts.py", file=sys.stderr)
        sys.exit(1)
    collection = json.loads(COLLECTION.read_text(encoding="utf-8"))
    workspace = os.environ.get("POSTMAN_WORKSPACE_ID", "").strip()
    result = api_request("POST", "/collections", {"collection": collection})
    uid = result.get("collection", {}).get("uid") or result.get("uid")
    if not uid:
        print(json.dumps(result, indent=2))
        print("Could not read collection uid from Postman response.", file=sys.stderr)
        sys.exit(1)
    mock_payload: dict = {"mock": {"collection": uid}}
    if workspace:
        mock_payload["mock"]["workspace"] = workspace
    mock_result = api_request("POST", "/mocks", mock_payload)
    mock = mock_result.get("mock", mock_result)
    mock_url = mock.get("mockUrl") or mock.get("url")
    print("Collection uid:", uid)
    print("Mock server URL:", mock_url)
    print()
    print("(Legacy) Postman mocks are optional; prefer postman/view-external-systems.supabase.postman_environment.json.")
    print("If using mocks, set every base URL in the mock environment to:")
    print(f"  {mock_url}")
    print()
    print("Per-system named credentials in Salesforce can all point at this host.")


if __name__ == "__main__":
    main()