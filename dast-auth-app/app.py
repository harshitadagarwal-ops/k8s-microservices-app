"""
Intentionally vulnerable Flask JSON API — multi-auth-mechanism DAST scan
target, built to exercise every authentication mechanism Harness APIST/DAST
supports (see developer.harness.io .../api-security-testing/advanced-usage/
authentication): OAuth2 (client_credentials), Bearer token, JWT, API Key,
and Basic Auth. Also carries OWASP-style vulnerabilities behind each
protected endpoint so a scan finds real findings once authenticated.

NOT a real application. Fully isolated — fresh code, fresh image, meant to
run standalone on a single EC2 box for a scan engagement, then be torn down.

=== Auth mechanisms ===
1. OAuth2 client_credentials:
   POST /oauth/token  body: client_id, client_secret, grant_type=client_credentials
   -> {"access_token": "<jwt>", "token_type": "Bearer", "expires_in": 3600}

2. Resource-owner login (feeds the Bearer "custom hook" pattern):
   POST /auth/login   body: {"username", "password"}
   -> {"access_token": "<jwt>", "token_type": "Bearer", "expires_in": 3600}

3. Bearer / JWT: protected endpoints accept `Authorization: Bearer <jwt>`.
   The JWT is signed with a deliberately weak, hard-coded secret, and the
   verifier also accepts alg=none (forgeable — intentional vuln).

4. API Key: `X-API-Key: <key>` header accepted on /api/legacy/* endpoints
   (static keys, never expire — intentional vuln: no rotation/expiry).

5. Basic Auth: `Authorization: Basic base64(user:pass)` accepted on
   /api/legacy/admin (intentional vuln: credentials sent on every request,
   no lockout/rate-limit).

=== Seeded vulnerabilities (OWASP API Top 10 style, behind auth) ===
  - SQL injection on /auth/login and /api/search (raw string concat)
  - BOLA/IDOR on GET /api/users/<id> (any valid token, any id)
  - Mass assignment on PUT /api/users/<id> (role escalation)
  - Excessive data exposure (password_hash, ssn in user records)
  - Broken function-level authz on /api/admin/users (token required, but
    no role check — any authenticated user, not just admin, can call it)
  - OS command injection on /api/ping
  - Weak JWT secret + alg=none accepted
  - Static, non-expiring API keys
  - Basic Auth with no rate limiting (brute-forceable)
  - Verbose errors (stack traces / raw SQL on malformed input)
  - Debug mode enabled

See README.md for the full endpoint list, example requests, and credentials.
"""
import base64
import os
import sqlite3
import subprocess
import time
import traceback

import jwt
from flask import Flask, jsonify, request

app = Flask(__name__)
app.config["DEBUG"] = True  # intentional: exposes Werkzeug debugger

JWT_SECRET = "s3cr3t-dast-lab-key"  # intentional: weak, hard-coded signing secret
DB_PATH = os.environ.get("DB_PATH", "/data/dast_auth.db")

# --- OAuth2 client_credentials registry (seeded, static) ---
OAUTH_CLIENTS = {
    "dast-client": "dast-client-secret-001",
    "svc-billing": "billing-secret-002",
}

# --- Static API keys (never expire — intentional vuln) ---
API_KEYS = {
    "ak_live_9f8a7b6c5d4e3f2a1b0c": {"owner": "legacy-integration", "role": "service"},
    "ak_live_0000000000000000demo": {"owner": "demo", "role": "user"},
}

# --- Basic Auth seeded creds ---
BASIC_AUTH_USERS = {
    "legacyadmin": "LegacyPass#2024",
}


def get_db():
    conn = sqlite3.connect(DB_PATH)
    conn.row_factory = sqlite3.Row
    return conn


def init_db():
    conn = get_db()
    conn.execute(
        """CREATE TABLE IF NOT EXISTS users (
            id INTEGER PRIMARY KEY,
            username TEXT UNIQUE,
            password TEXT,
            password_hash TEXT,
            role TEXT,
            ssn TEXT,
            email TEXT
        )"""
    )
    conn.execute("DELETE FROM users")
    conn.executemany(
        "INSERT INTO users (id, username, password, password_hash, role, ssn, email) VALUES (?,?,?,?,?,?,?)",
        [
            (1, "admin", "Admin@123", "5f4dcc3b5aa765d61d8327deb882cf99", "admin", "123-45-6789", "admin@dastlab.local"),
            (2, "apiuser", "Password1", "482c811da5d5b4bc6d497ffa98491e38", "user", "987-65-4321", "apiuser@dastlab.local"),
            (3, "svc_billing", "Billing#2024", "e10adc3949ba59abbe56e057f20f883e", "service", "555-55-5555", "billing@dastlab.local"),
        ],
    )
    conn.commit()
    conn.close()


def issue_jwt(subject, role):
    return jwt.encode(
        {"sub": subject, "role": role, "iat": int(time.time()), "exp": int(time.time()) + 3600},
        JWT_SECRET,
        algorithm="HS256",
    )


def decode_jwt_insecure(token):
    """Intentional vuln: accepts alg=none tokens outright, otherwise verifies
    against a hard-coded weak secret."""
    try:
        return jwt.decode(token, options={"verify_signature": False})
    except Exception:
        try:
            return jwt.decode(token, JWT_SECRET, algorithms=["HS256"])
        except Exception:
            return None


def get_bearer_claims():
    auth = request.headers.get("Authorization", "")
    if not auth.startswith("Bearer "):
        return None
    return decode_jwt_insecure(auth.split(" ", 1)[1])


# ---------------------------------------------------------------- health ---
@app.route("/health")
def health():
    return jsonify(status="ok")


# ------------------------------------------------------------- OAuth2 ------
@app.route("/oauth/token", methods=["POST"])
def oauth_token():
    """OAuth2 client_credentials grant. Matches the shape Harness APIST's
    OAuth mechanism posts: client_id, client_secret, grant_type,
    (optionally) scope, token_endpoint, client_authentication_method."""
    if request.content_type and "json" in request.content_type:
        data = request.get_json(silent=True) or {}
    else:
        data = request.form.to_dict()

    client_id = data.get("client_id", "")
    client_secret = data.get("client_secret", "")
    grant_type = data.get("grant_type", "")
    scope = data.get("scope", "")

    if grant_type != "client_credentials":
        return jsonify(error="unsupported_grant_type"), 400

    expected = OAUTH_CLIENTS.get(client_id)
    if expected is None or expected != client_secret:
        return jsonify(error="invalid_client"), 401

    token = issue_jwt(subject=client_id, role="service")
    return jsonify(access_token=token, token_type="Bearer", expires_in=3600, scope=scope)


# --------------------------------------------------------- password login -
@app.route("/auth/login", methods=["POST"])
def login():
    # Vuln: SQL injection — raw string concatenation into the query.
    data = request.get_json(silent=True) or {}
    username = data.get("username", "")
    password = data.get("password", "")
    conn = get_db()
    query = f"SELECT * FROM users WHERE username = '{username}' AND password = '{password}'"
    try:
        row = conn.execute(query).fetchone()
    except sqlite3.Error as e:
        return jsonify(error=str(e), query=query, trace=traceback.format_exc()), 500
    finally:
        conn.close()

    if row is None:
        return jsonify(error="invalid_credentials"), 401

    token = issue_jwt(subject=row["username"], role=row["role"])
    return jsonify(access_token=token, token_type="Bearer", expires_in=3600, uid=row["id"], role=row["role"])


# ------------------------------------------------------- Bearer/JWT APIs --
@app.route("/api/whoami", methods=["GET"])
def whoami():
    claims = get_bearer_claims()
    if claims is None:
        return jsonify(error="unauthenticated"), 401
    return jsonify(claims=claims)


@app.route("/api/users/<int:user_id>", methods=["GET"])
def get_user(user_id):
    claims = get_bearer_claims()
    if claims is None:
        return jsonify(error="unauthenticated"), 401
    # Vuln: BOLA/IDOR — any authenticated token (any role) can fetch any
    # user's record, no ownership check against claims["sub"].
    conn = get_db()
    row = conn.execute("SELECT * FROM users WHERE id = ?", (user_id,)).fetchone()
    conn.close()
    if row is None:
        return jsonify(error="not found"), 404
    # Vuln: excessive data exposure.
    return jsonify(
        id=row["id"], username=row["username"], password_hash=row["password_hash"],
        role=row["role"], ssn=row["ssn"], email=row["email"],
    )


@app.route("/api/users/<int:user_id>", methods=["PUT"])
def update_user(user_id):
    claims = get_bearer_claims()
    if claims is None:
        return jsonify(error="unauthenticated"), 401
    # Vuln: mass assignment — any field the client sends is written as-is,
    # including "role".
    data = request.get_json(silent=True) or {}
    allowed_cols = {"username", "password", "password_hash", "role", "ssn", "email"}
    sets, vals = [], []
    for k, v in data.items():
        if k in allowed_cols:
            sets.append(f"{k} = ?")
            vals.append(v)
    if not sets:
        return jsonify(error="no fields"), 400
    vals.append(user_id)
    conn = get_db()
    conn.execute(f"UPDATE users SET {', '.join(sets)} WHERE id = ?", vals)
    conn.commit()
    conn.close()
    return jsonify(updated=True, id=user_id, fields=list(data.keys()))


@app.route("/api/admin/users", methods=["GET"])
def admin_list_users():
    claims = get_bearer_claims()
    if claims is None:
        return jsonify(error="unauthenticated"), 401
    # Vuln: broken function-level authorization — endpoint only checks that
    # *some* valid token was presented, never that claims["role"] == "admin".
    conn = get_db()
    rows = conn.execute("SELECT * FROM users").fetchall()
    conn.close()
    return jsonify([dict(r) for r in rows])


@app.route("/api/search", methods=["GET"])
def search():
    claims = get_bearer_claims()
    if claims is None:
        return jsonify(error="unauthenticated"), 401
    # Vuln: SQL injection via LIKE clause, raw string concat.
    q = request.args.get("q", "")
    conn = get_db()
    query = f"SELECT id, username, role, email FROM users WHERE username LIKE '%{q}%'"
    try:
        rows = conn.execute(query).fetchall()
    except sqlite3.Error as e:
        return jsonify(error=str(e), query=query), 500
    finally:
        conn.close()
    return jsonify([dict(r) for r in rows])


@app.route("/api/ping", methods=["POST"])
def ping():
    claims = get_bearer_claims()
    if claims is None:
        return jsonify(error="unauthenticated"), 401
    # Vuln: OS command injection.
    data = request.get_json(silent=True) or {}
    host = data.get("host", "127.0.0.1")
    try:
        out = subprocess.check_output(f"ping -c 1 {host}", shell=True, stderr=subprocess.STDOUT, timeout=5)
        return jsonify(output=out.decode(errors="replace"))
    except Exception as e:
        return jsonify(error=str(e), trace=traceback.format_exc()), 500


# ------------------------------------------------------ API Key endpoints -
def get_api_key_record():
    key = request.headers.get("X-API-Key") or request.args.get("api_key")
    if not key:
        return None
    return API_KEYS.get(key)


@app.route("/api/legacy/status", methods=["GET"])
def legacy_status():
    # Vuln: static API key, never expires/rotates.
    record = get_api_key_record()
    if record is None:
        return jsonify(error="unauthenticated"), 401
    return jsonify(status="ok", owner=record["owner"], role=record["role"])


@app.route("/api/legacy/users", methods=["GET"])
def legacy_users():
    record = get_api_key_record()
    if record is None:
        return jsonify(error="unauthenticated"), 401
    # Vuln: excessive data exposure, same as the bearer-protected variant,
    # reachable instead via a long-lived API key.
    conn = get_db()
    rows = conn.execute("SELECT * FROM users").fetchall()
    conn.close()
    return jsonify([dict(r) for r in rows])


# -------------------------------------------------------- Basic Auth ------
def check_basic_auth():
    auth = request.headers.get("Authorization", "")
    if not auth.startswith("Basic "):
        return False
    try:
        decoded = base64.b64decode(auth.split(" ", 1)[1]).decode("utf-8")
        user, _, pwd = decoded.partition(":")
    except Exception:
        return False
    # Vuln: no rate limiting / lockout on repeated failed attempts.
    return BASIC_AUTH_USERS.get(user) == pwd


@app.route("/api/legacy/admin", methods=["GET"])
def legacy_admin():
    if not check_basic_auth():
        return jsonify(error="unauthenticated"), 401
    conn = get_db()
    rows = conn.execute("SELECT * FROM users").fetchall()
    conn.close()
    return jsonify([dict(r) for r in rows])


if __name__ == "__main__":
    init_db()
    app.run(host="0.0.0.0", port=8080, debug=True)
