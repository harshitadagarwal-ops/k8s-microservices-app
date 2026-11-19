# DAST Lab App

**Intentionally vulnerable.** Deployed only for authorized DAST scanning in the
`dast-lab` namespace. Do not reuse this code or these credentials anywhere else.
Public ALB exposure for this app was an explicit, accepted risk decision — see
chat history. Tear down with `kubectl delete -k manifests-dast-lab/` when the
scan engagement is done.

## Seeded accounts
| username | password |
|---|---|
| admin    | Admin@123 |
| testuser | Password1 |

## Seeded vulnerabilities
1. SQL injection on `POST /login` (string-concatenated query, `username`/`password` fields)
2. Reflected XSS on `GET /search?q=`
3. Session cookie missing `Secure` / `HttpOnly` / `SameSite`
4. Flask debug mode on (verbose stack traces)
5. Missing security headers (CSP, X-Frame-Options, HSTS, X-Content-Type-Options)
6. No login rate limiting / account lockout
7. IDOR on `GET /profile?id=` — any session can view any user's profile by id
