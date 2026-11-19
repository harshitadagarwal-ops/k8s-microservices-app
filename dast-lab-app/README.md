# DAST Lab App

**Intentionally vulnerable.** Deployed only for authorized DAST scanning in the
`dast-lab` namespace. Do not reuse this code or these credentials anywhere else.
Public ALB exposure for this app was an explicit, accepted risk decision — see
chat history. Tear down with `kubectl delete -k manifests-dast-lab/` when the
scan engagement is done.

## Site map
| Page | Path | Notes |
|---|---|---|
| Login | `/` | entry point |
| Dashboard | `/dashboard` | home page after login, links to everything |
| Profile | `/profile?id=` | IDOR target |
| Search | `/search?q=` | reflected XSS target |
| Products | `/products` | listing |
| Product detail | `/products/<id>` | detail page |
| Feedback | `/feedback` | GET form + public wall, stored XSS target |
| Admin panel | `/admin` | broken access control target |
| Logout | `/logout?next=` | open redirect target |

## Seeded accounts
| username | password | role |
|---|---|---|
| admin    | Admin@123 | admin |
| testuser | Password1 | regular user |

## Seeded vulnerabilities
1. SQL injection on `POST /login` (string-concatenated query, `username`/`password` fields)
2. Reflected XSS on `GET /search?q=`
3. Stored XSS on `POST /feedback` (`author`/`comment` fields, rendered unescaped on the public wall)
4. Session cookie missing `Secure` / `HttpOnly` / `SameSite`
5. Flask debug mode on (verbose stack traces)
6. Missing security headers (CSP, X-Frame-Options, HSTS, X-Content-Type-Options)
7. No login rate limiting / account lockout
8. IDOR on `GET /profile?id=` — any session can view any user's profile by id
9. Broken access control on `GET /admin` — checks only that a session exists,
   not that the user holds the admin role (log in as `testuser`, visit `/admin`)
10. Open redirect on `GET /logout?next=` — redirect target is not validated
