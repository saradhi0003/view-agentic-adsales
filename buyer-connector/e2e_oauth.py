#!/usr/bin/env python3
"""End-to-end OAuth checks against a deployed View connector.

Reads every secret from the environment. Does not print tokens, codes, or keys.

    VIEW_CONNECTOR_URL=https://example.test \\
    VIEW_CONNECTOR_KEY=... \\
    SUPABASE_URL=... \\
    SUPABASE_SECRET_KEY=... \\
    python3 buyer-connector/e2e_oauth.py
"""
from __future__ import annotations

import base64
import hashlib
import html
import json
import os
import re
import secrets
import sys
import urllib.error
import urllib.parse
import urllib.request

BASE = os.environ.get("VIEW_CONNECTOR_URL", "").rstrip("/")
KEY = os.environ.get("VIEW_CONNECTOR_KEY", "")
SB_URL = os.environ.get("SUPABASE_URL", "").rstrip("/")
SB_SECRET = os.environ.get("SUPABASE_SECRET_KEY", "")
REDIRECT = "https://claude.ai/api/mcp/auth_callback"
RESULTS: list[bool] = []


def need_env() -> None:
    missing = [name for name, value in (
        ("VIEW_CONNECTOR_URL", BASE),
        ("VIEW_CONNECTOR_KEY", KEY),
        ("SUPABASE_URL", SB_URL),
        ("SUPABASE_SECRET_KEY", SB_SECRET),
    ) if not value]
    if missing:
        sys.exit("missing environment variables: " + ", ".join(missing))


def check(label: str, ok: bool, detail: str = "") -> None:
    RESULTS.append(bool(ok))
    suffix = f" ({detail})" if detail and not ok else ""
    print(("PASS " if ok else "FAIL ") + label + suffix)


def http(method: str, url: str, payload=None, form: bool = False, headers=None):
    body = None
    hdrs = dict(headers or {})
    if payload is not None:
        if form:
            body = urllib.parse.urlencode(payload).encode()
            hdrs.setdefault("Content-Type", "application/x-www-form-urlencoded")
        else:
            body = json.dumps(payload).encode()
            hdrs.setdefault("Content-Type", "application/json")
    req = urllib.request.Request(url, data=body, headers=hdrs, method=method)
    try:
        with urllib.request.urlopen(req, timeout=30) as resp:
            return resp.status, dict(resp.headers), resp.read().decode()
    except urllib.error.HTTPError as err:
        return err.code, dict(err.headers), err.read().decode()


def admin(path: str, payload: dict):
    return http(
        "POST",
        SB_URL + path,
        payload,
        headers={"apikey": SB_SECRET, "Authorization": "Bearer " + SB_SECRET},
    )


def rpc(token: str, method: str, params: dict, id_: int = 1):
    status, headers, body = http(
        "POST",
        BASE + "/mcp",
        {"jsonrpc": "2.0", "id": id_, "method": method, "params": params},
        headers={"Authorization": "Bearer " + token, "Accept": "application/json"},
    )
    parsed = json.loads(body) if body else {}
    return status, headers, parsed


def ask(token: str, message: str):
    status, headers, parsed = rpc(
        token,
        "tools/call",
        {"name": "ask_view_seller", "arguments": {"message": message}},
        id_=2,
    )
    text = ""
    result = parsed.get("result") or {}
    content = result.get("content") or []
    if content:
        text = content[0].get("text") or ""
    session_id = (result.get("structuredContent") or {}).get("session_id")
    return text, session_id


def full_oauth(email: str) -> str:
    status, _, body = http("POST", BASE + "/register", {"client_name": "Claude", "redirect_uris": [REDIRECT]})
    client_id = json.loads(body)["client_id"]
    check("dynamic client registration " + email, status == 201)
    verifier = secrets.token_urlsafe(40)
    challenge = base64.urlsafe_b64encode(hashlib.sha256(verifier.encode()).digest()).decode().rstrip("=")
    query = urllib.parse.urlencode({
        "response_type": "code",
        "client_id": client_id,
        "redirect_uri": REDIRECT,
        "state": "s1",
        "code_challenge": challenge,
        "code_challenge_method": "S256",
    })
    status, _, body = http("GET", BASE + "/authorize?" + query)
    check("authorize page " + email, status == 200 and "Email me a sign-in code" in body)
    ctx = html.unescape(re.search(r'name="ctx" value="([^"]+)"', body).group(1))
    status, _, body = http("POST", BASE + "/authorize", {"ctx": ctx, "email": email}, form=True)
    check("code page shown " + email, status == 200 and 'name="ticket"' in body, str(status))
    ticket = html.unescape(re.search(r'name="ticket" value="([^"]+)"', body).group(1))
    if email == "demo.advertiser@viewdemo.test":
        status, _, body = http("POST", BASE + "/authorize", {"ticket": ticket, "otp": "00000000"}, form=True)
        check("wrong code shows clear error", status == 401 and "wrong or has expired" in body, str(status))
    generated = json.loads(admin("/auth/v1/admin/generate_link", {"type": "magiclink", "email": email})[2])
    otp = generated["email_otp"]
    status, headers, body = http("POST", BASE + "/authorize", {"ticket": ticket, "otp": otp}, form=True)
    location = headers.get("Location") or headers.get("location") or ""
    parsed = urllib.parse.parse_qs(urllib.parse.urlparse(location).query)
    check(
        "code accepted, 302 to Claude redirect with state " + email,
        status == 302 and location.startswith(REDIRECT) and parsed.get("state") == ["s1"] and "code" in parsed,
        str(status),
    )
    status, _, body = http(
        "POST",
        BASE + "/token",
        {
            "grant_type": "authorization_code",
            "code": parsed["code"][0],
            "client_id": client_id,
            "redirect_uri": REDIRECT,
            "code_verifier": verifier,
        },
        form=True,
    )
    access = json.loads(body)["access_token"]
    check("token " + email, status == 200)
    status, _, parsed_rpc = rpc(access, "initialize", {
        "protocolVersion": "2025-06-18",
        "capabilities": {},
        "clientInfo": {"name": "claude", "version": "1"},
    })
    check("MCP initialize " + email, status == 200)
    status, _, parsed_rpc = rpc(access, "tools/list", {})
    check("tools/list " + email, status == 200 and parsed_rpc["result"]["tools"][0]["name"] == "ask_view_seller")
    return access


def main() -> None:
    need_env()
    status, _, parsed = rpc(KEY, "initialize", {
        "protocolVersion": "2025-06-18",
        "capabilities": {},
        "clientInfo": {"name": "t", "version": "1"},
    })
    check("MCP initialize (shared key)", status == 200 and parsed["result"]["serverInfo"]["name"] == "view-connector")

    advertiser = full_oauth("demo.advertiser@viewdemo.test")
    reply, _ = ask(advertiser, "What is the list price for 2M CTV impressions for Brightside Insurance?")
    print("  ADV:", reply[:170].replace("\n", " "))
    check("advertiser Brightside list price $84,000", "84,000" in reply and "unavailable" not in reply.lower())

    agency = full_oauth("demo.agency@viewdemo.test")
    reply, _ = ask(agency, "I want a quote for 2M CTV impressions.")
    print("  AGENCY no client:", reply[:170].replace("\n", " "))
    check("agency no client -> asks which", "which" in reply.lower() and "Bluepeak" in reply)
    reply, _ = ask(agency, "Quote 2M CTV impressions for Crestline Bank.")
    print("  AGENCY off-list:", reply[:200].replace("\n", " "))
    check("agency off-list refused", "84,000" not in reply and "list" in reply.lower())
    reply, _ = ask(agency, "Quote 2M CTV impressions for Bluepeak Social.")
    print("  AGENCY on-list:", reply[:170].replace("\n", " "))
    check("agency on-list quote", "84,000" in reply)

    direct = full_oauth("demo.direct@viewdemo.test")
    reply, _ = ask(direct, "Please quote 2M CTV impressions for Capricorn Coffee.")
    print("  DIRECT:", reply[:170].replace("\n", " "))
    check("Capricorn quote $84,000", "84,000" in reply and "unavailable" not in reply.lower())

    seller_email = os.environ.get("VIEW_E2E_SELLER_EMAIL", "seller@example.test")
    seller = full_oauth(seller_email)
    reply, _ = ask(seller, "Quote 2M CTV impressions for Bluepeak Media.")
    print("  " + seller_email + " (agency):", reply[:170].replace("\n", " "))
    check("example seller buyer works", "84,000" in reply)
    print("SUMMARY", sum(RESULTS), "/", len(RESULTS))
    sys.exit(0 if RESULTS and all(RESULTS) else 1)


if __name__ == "__main__":
    main()
