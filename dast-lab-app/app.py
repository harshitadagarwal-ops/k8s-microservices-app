"""
Intentionally vulnerable Flask login app — DAST test target.

Deployed into the isolated `dast-lab` namespace for authorized security
scanning (DAST) only. DO NOT reuse this code, these patterns, or these
credentials in any real application.

Seeded vulnerabilities (for scanner coverage):
  1. SQL injection on /login (raw string-formatted query)
  2. Reflected XSS on /search (unescaped query param in response)
  3. Session cookie missing Secure/HttpOnly/SameSite
  4. Flask debug mode on -> verbose stack traces leak internals
  5. Missing security headers (CSP, X-Frame-Options, HSTS, X-Content-Type-Options)
  6. No login rate limiting / account lockout (brute force possible)
  7. IDOR on /profile?id= (no ownership check, sequential ids)
  8. Hardcoded/weak credentials
"""
import os
import sqlite3

from flask import Flask, request, render_template, redirect, url_for, session, g

app = Flask(__name__)
app.secret_key = "dast-lab-static-secret-not-for-production"  # weak, static secret key (intentional)
# VULN 3 (source-level): disable Flask's default cookie hardening so the
# session cookie ships without Secure/HttpOnly/SameSite.
app.config.update(
    SESSION_COOKIE_HTTPONLY=False,
    SESSION_COOKIE_SECURE=False,
    SESSION_COOKIE_SAMESITE=None,
)

DB_PATH = os.environ.get("DB_PATH", "/data/dast_lab.db")


def get_db():
    if "db" not in g:
        g.db = sqlite3.connect(DB_PATH)
    return g.db


@app.teardown_appcontext
def close_db(_exc):
    db = g.pop("db", None)
    if db is not None:
        db.close()


def init_db():
    os.makedirs(os.path.dirname(DB_PATH), exist_ok=True)
    conn = sqlite3.connect(DB_PATH)
    conn.execute(
        """CREATE TABLE IF NOT EXISTS users (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            username TEXT UNIQUE NOT NULL,
            password TEXT NOT NULL,
            bio TEXT
        )"""
    )
    # Seed users (plaintext passwords: intentional, this is a scan target, not real auth).
    seed = [
        ("admin", "Admin@123", "Site administrator account."),
        ("testuser", "Password1", "Regular test account for scanning."),
    ]
    for username, password, bio in seed:
        conn.execute(
            "INSERT OR IGNORE INTO users (username, password, bio) VALUES (?, ?, ?)",
            (username, password, bio),
        )
    conn.commit()
    conn.close()


@app.route("/health")
def health():
    return {"status": "ok"}, 200


@app.route("/", methods=["GET"])
def index():
    if session.get("user"):
        return redirect(url_for("profile", id=session.get("user_id", 1)))
    return render_template("login.html", error=None)


@app.route("/login", methods=["POST"])
def login():
    # VULN 1: SQL injection — username/password are concatenated directly
    # into the query instead of using parameter binding.
    username = request.form.get("username", "")
    password = request.form.get("password", "")
    db = get_db()
    query = (
        "SELECT id, username FROM users WHERE username = '"
        + username
        + "' AND password = '"
        + password
        + "'"
    )
    cur = db.execute(query)
    row = cur.fetchone()
    if row:
        session["user"] = row[1]
        session["user_id"] = row[0]
        return redirect(url_for("profile", id=row[0]))
    return render_template("login.html", error="Invalid username or password"), 401


@app.route("/logout")
def logout():
    session.clear()
    return redirect(url_for("index"))


@app.route("/profile")
def profile():
    # VULN 7: IDOR — any logged-in user can view any profile by id,
    # no check that the requested id belongs to the logged-in user.
    if not session.get("user"):
        return redirect(url_for("index"))
    user_id = request.args.get("id", session.get("user_id", 1))
    db = get_db()
    row = db.execute(
        "SELECT id, username, bio FROM users WHERE id = ?", (user_id,)
    ).fetchone()
    if not row:
        return "User not found", 404
    return render_template("profile.html", user_id=row[0], username=row[1], bio=row[2])


@app.route("/search")
def search():
    # VULN 2: Reflected XSS — the query string is echoed back unescaped.
    q = request.args.get("q", "")
    results_html = f"<p>You searched for: {q}</p><p>No results found.</p>"
    return render_template("search.html", results_html=results_html)


@app.after_request
def set_cookie_flags(response):
    # VULN 3: session cookie intentionally left without Secure/HttpOnly/SameSite.
    # Flask/Werkzeug may emit these attributes in different orders/casing, so
    # strip any attribute token rather than matching one exact string.
    headers = response.headers.getlist("Set-Cookie")
    if headers:
        del response.headers["Set-Cookie"]
        for cookie in headers:
            parts = [p for p in cookie.split("; ")]
            kept = [p for p in parts if p.split("=")[0].strip().lower() not in ("httponly", "secure", "samesite")]
            response.headers.add("Set-Cookie", "; ".join(kept))
    # VULN 5: no CSP / X-Frame-Options / HSTS / X-Content-Type-Options set anywhere.
    return response


if __name__ == "__main__":
    init_db()
    # VULN 4: debug mode on in a reachable deployment leaks stack traces.
    app.run(host="0.0.0.0", port=8080, debug=True)
