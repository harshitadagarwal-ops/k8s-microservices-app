"""
Intentionally vulnerable Flask web app — DAST test target.

Deployed into the isolated `dast-lab` namespace for authorized security
scanning (DAST) only. DO NOT reuse this code, these patterns, or these
credentials in any real application.

Site map (multi-page, for crawler coverage):
  /                 -> login
  /dashboard        -> home page after login, links to everything else
  /profile?id=      -> user profile (IDOR)
  /search?q=        -> search (reflected XSS)
  /products         -> product listing, product detail via /products/<id>
  /feedback         -> feedback form + public feedback wall (stored XSS)
  /admin            -> admin panel (broken access control)
  /logout?next=     -> logout (open redirect)

Seeded vulnerabilities (for scanner coverage):
  1. SQL injection on /login (raw string-formatted query)
  2. Reflected XSS on /search (unescaped query param in response)
  3. Stored XSS on /feedback (unescaped comment rendered on the public wall)
  4. Session cookie missing Secure/HttpOnly/SameSite
  5. Flask debug mode on -> verbose stack traces leak internals
  6. Missing security headers (CSP, X-Frame-Options, HSTS, X-Content-Type-Options)
  7. No login rate limiting / account lockout (brute force possible)
  8. IDOR on /profile?id= (no ownership check, sequential ids)
  9. Broken access control on /admin (checks session existence, not role)
  10. Open redirect on /logout?next= (unvalidated redirect target)
  11. Hardcoded/weak credentials
"""
import os
import sqlite3

from flask import Flask, request, render_template, redirect, url_for, session, g

app = Flask(__name__)
app.secret_key = "dast-lab-static-secret-not-for-production"  # weak, static secret key (intentional)
# VULN 4 (source-level): disable Flask's default cookie hardening so the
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
            bio TEXT,
            is_admin INTEGER NOT NULL DEFAULT 0
        )"""
    )
    conn.execute(
        """CREATE TABLE IF NOT EXISTS products (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL,
            description TEXT NOT NULL,
            price TEXT NOT NULL
        )"""
    )
    conn.execute(
        """CREATE TABLE IF NOT EXISTS feedback (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            author TEXT NOT NULL,
            comment TEXT NOT NULL
        )"""
    )
    # Seed users (plaintext passwords: intentional, this is a scan target, not real auth).
    users = [
        ("admin", "Admin@123", "Site administrator account.", 1),
        ("testuser", "Password1", "Regular test account for scanning.", 0),
    ]
    for username, password, bio, is_admin in users:
        conn.execute(
            "INSERT OR IGNORE INTO users (username, password, bio, is_admin) VALUES (?, ?, ?, ?)",
            (username, password, bio, is_admin),
        )
    products = [
        ("Widget Pro", "A reliable widget for everyday use.", "$19.99"),
        ("Gadget Max", "Premium gadget with extended warranty.", "$49.99"),
        ("Gizmo Lite", "Budget-friendly gizmo, basic features.", "$9.99"),
    ]
    for name, desc, price in products:
        conn.execute(
            "INSERT OR IGNORE INTO products (name, description, price) VALUES (?, ?, ?)",
            (name, desc, price),
        )
    conn.commit()
    conn.close()


def current_user():
    if not session.get("user"):
        return None
    db = get_db()
    return db.execute(
        "SELECT id, username, bio, is_admin FROM users WHERE id = ?",
        (session.get("user_id"),),
    ).fetchone()


@app.route("/health")
def health():
    return {"status": "ok"}, 200


@app.route("/", methods=["GET"])
def index():
    if session.get("user"):
        return redirect(url_for("dashboard"))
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
        return redirect(url_for("dashboard"))
    return render_template("login.html", error="Invalid username or password"), 401


@app.route("/logout")
def logout():
    session.clear()
    # VULN 10: open redirect — "next" is trusted and redirected to as-is,
    # with no check that it's a same-site relative path.
    next_url = request.args.get("next")
    if next_url:
        return redirect(next_url)
    return redirect(url_for("index"))


@app.route("/dashboard")
def dashboard():
    user = current_user()
    if not user:
        return redirect(url_for("index"))
    return render_template("dashboard.html", username=user[1], is_admin=bool(user[3]))


@app.route("/profile")
def profile():
    # VULN 8: IDOR — any logged-in user can view any profile by id,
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


@app.route("/products")
def products():
    db = get_db()
    rows = db.execute("SELECT id, name, description, price FROM products").fetchall()
    return render_template("products.html", products=rows)


@app.route("/products/<int:product_id>")
def product_detail(product_id):
    db = get_db()
    row = db.execute(
        "SELECT id, name, description, price FROM products WHERE id = ?", (product_id,)
    ).fetchone()
    if not row:
        return "Product not found", 404
    return render_template("product_detail.html", product=row)


@app.route("/feedback", methods=["GET", "POST"])
def feedback():
    db = get_db()
    if request.method == "POST":
        author = request.form.get("author", "anonymous")
        comment = request.form.get("comment", "")
        # Stored as-is; rendered unescaped in the template -> VULN 3 (stored XSS).
        db.execute(
            "INSERT INTO feedback (author, comment) VALUES (?, ?)", (author, comment)
        )
        db.commit()
        return redirect(url_for("feedback"))
    rows = db.execute("SELECT author, comment FROM feedback ORDER BY id DESC").fetchall()
    return render_template("feedback.html", entries=rows)


@app.route("/admin")
def admin():
    # VULN 9: broken access control — this only checks that *someone* is
    # logged in, not that they hold the admin role, so any authenticated
    # user (e.g. testuser) can reach the admin panel.
    if not session.get("user"):
        return redirect(url_for("index"))
    db = get_db()
    users = db.execute("SELECT id, username, is_admin FROM users").fetchall()
    return render_template("admin.html", users=users, viewer=session.get("user"))


@app.after_request
def set_cookie_flags(response):
    # VULN 4: session cookie intentionally left without Secure/HttpOnly/SameSite.
    # Flask/Werkzeug may emit these attributes in different orders/casing, so
    # strip any attribute token rather than matching one exact string.
    headers = response.headers.getlist("Set-Cookie")
    if headers:
        del response.headers["Set-Cookie"]
        for cookie in headers:
            parts = [p for p in cookie.split("; ")]
            kept = [p for p in parts if p.split("=")[0].strip().lower() not in ("httponly", "secure", "samesite")]
            response.headers.add("Set-Cookie", "; ".join(kept))
    # VULN 6: no CSP / X-Frame-Options / HSTS / X-Content-Type-Options set anywhere.
    return response


if __name__ == "__main__":
    init_db()
    # VULN 5: debug mode on in a reachable deployment leaks stack traces.
    app.run(host="0.0.0.0", port=8080, debug=True)
