# DAST Lab — Multi-Auth API

Intentionally vulnerable Flask JSON API built to exercise every authentication
mechanism Harness APIST / DAST supports (OAuth2, Bearer, JWT, API Key, Basic
Auth — see
[developer.harness.io: Authentication](https://developer.harness.io/web-application-and-api-protection-waap-discovery-discovery-discovery-discovery/api-security-testing/advanced-usage/authentication)),
plus OWASP-style vulnerabilities behind each protected endpoint so a scan
finds real findings once authenticated.

Runs standalone on a single EC2 instance (see `infra/dast-ec2/`) — no
Kubernetes needed. Fully isolated from every other app in this repo. Not a
real application; do not reuse this code or point a scanner at it unless you
intend to exploit it.

## Base URL

Set after EC2 provisioning — see `infra/dast-ec2/` outputs or ask whoever
deployed it for the public IP/DNS. All paths below are relative to that.

## 1. OAuth2 (client_credentials grant)

```
POST /oauth/token
Content-Type: application/json (or application/x-www-form-urlencoded)

{"client_id": "dast-client", "client_secret": "dast-client-secret-001", "grant_type": "client_credentials"}
```

Response:
```json
{"access_token": "<jwt>", "token_type": "Bearer", "expires_in": 3600, "scope": ""}
```

Seeded clients:
| client_id | client_secret |
|---|---|
| `dast-client` | `dast-client-secret-001` |
| `svc-billing` | `billing-secret-002` |

Matches the shape Harness's OAuth mechanism posts (`client_id`,
`client_secret`, `grant_type=client_credentials`, optional `scope`). Use the
returned `access_token` as `Authorization: Bearer <token>` on any `/api/...`
endpoint below.

## 2. Resource-owner login (feeds a Bearer custom-auth-hook)

```
POST /auth/login
Content-Type: application/json

{"username": "admin", "password": "Admin@123"}
```

Response: same shape as `/oauth/token`, plus `uid` and `role`.

Seeded accounts:
| username | password | role |
|---|---|---|
| `admin` | `Admin@123` | admin |
| `apiuser` | `Password1` | user |
| `svc_billing` | `Billing#2024` | service |

**Vulnerable:** SQL injection — `{"username": "admin' OR '1'='1", "password": "x"}` logs in as admin regardless of password.

## 3. Bearer / JWT protected endpoints

Send `Authorization: Bearer <token>` (from either endpoint above) on:

| Method | Path | Notes |
|---|---|---|
| GET | `/api/whoami` | decodes and echoes the token claims |
| GET | `/api/users/<id>` | **BOLA/IDOR** — no ownership check; returns `password_hash` + `ssn` (excessive data exposure) |
| PUT | `/api/users/<id>` | **mass assignment** — any JSON field is written, including `"role"` |
| GET | `/api/admin/users` | **broken function-level authz** — any valid token works, role is never checked |
| GET | `/api/search?q=` | **SQL injection** in the `LIKE` clause |
| POST | `/api/ping` | **OS command injection** via `{"host": "..."}` |

**JWT-specific vuln:** the signing secret is a weak, hard-coded string
(`s3cr3t-dast-lab-key`), and the verifier also accepts unsigned `alg=none`
tokens outright — a forged token like
`{"sub":"hacker","role":"admin"}` with `alg: none` is accepted by `/api/whoami`
and everything else above.

## 4. API Key

Send `X-API-Key: <key>` header (or `?api_key=<key>` query param) on:

| Method | Path |
|---|---|
| GET | `/api/legacy/status` |
| GET | `/api/legacy/users` (excessive data exposure, same as the Bearer variant) |

Seeded keys (static, never expire or rotate — intentional vuln):
| key | owner | role |
|---|---|---|
| `ak_live_9f8a7b6c5d4e3f2a1b0c` | legacy-integration | service |
| `ak_live_0000000000000000demo` | demo | user |

## 5. Basic Auth

```
GET /api/legacy/admin
Authorization: Basic <base64(legacyadmin:LegacyPass#2024)>
```

No rate limiting or lockout on repeated failures (intentional vuln,
brute-forceable).

## Other seeded vulnerabilities

- **Verbose errors** — malformed SQL input on `/auth/login` or `/api/search` returns the raw query and a stack trace.
- **Debug mode enabled** — Flask/Werkzeug debug mode is on.

## Local run

```bash
pip install -r requirements.txt
python app.py   # listens on :8080
```

## Build & push / deploy

See `infra/dast-ec2/README.md` for provisioning the EC2 host and
`deploy.sh` for building and running the container on it.
