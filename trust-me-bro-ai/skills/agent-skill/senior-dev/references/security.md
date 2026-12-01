# Security — OWASP Top 10:2025

Source: OWASP Top 10:2025 — https://top10.owasp.org/2025/ (update this file when
OWASP releases a new edition)

## Check

| # | category | a review flags |
|---|---|---|
| A01 | Broken Access Control | a user can reach data or actions that aren't theirs — no permission check per object (an id taken from the request and trusted); the server fetching a URL the user supplied (SSRF) |
| A02 | Security Misconfiguration | default credentials, debug mode in production, open CORS, missing security headers |
| A03 | Software Supply Chain Failures | dependencies not pinned or tracked (direct and transitive), outdated or unsupported packages, a package from an untrusted source, one person able to ship to production without review |
| A04 | Cryptographic Failures | sensitive data unencrypted in transit or at rest, an old or weak algorithm, a key in the code, passwords not stored with a slow password hash |
| A05 | Injection | untrusted data reaching a query, command or template without parameters — including data read back from your own database (second-order); output not encoded for where it lands (XSS) |
| A06 | Insecure Design | a flow with no control against abuse by design — business logic that can be gamed (e.g. a coupon used twice), no limit against bots, a misuse case with no test |
| A07 | Authentication Failures | weak passwords allowed, no protection against guessing, a session or token that isn't invalidated, a token accepted without proper checks |
| A08 | Software or Data Integrity Failures | trusting data, updates or serialized objects without checking they weren't changed |
| A09 | Security Logging & Alerting Failures | a security event (failed login, access denied) not logged or alerted; secrets or personal data written to logs |
| A10 | Mishandling of Exceptional Conditions | an error that fails open, an uncaught exception or unchecked return value, an error message that leaks internals, a failure that leaves a transaction half-done instead of rolling back |
