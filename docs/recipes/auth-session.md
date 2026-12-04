---
name: auth-session
category: recipe
version: 1
token_budget: 1500
description: Cookie vs Bearer lifecycles, route guards, and refresh token rotation.
---

# Authentication & Session Boundary Recipe

Security invariants and canonical patterns for browser sessions and API authentication.

---

## 1. Non-Negotiable Invariants

- **Storage Isolation by Client**:
  - **Browser**: Store session tokens in `HttpOnly` cookies, `Secure` in production, defaulting to `SameSite=Lax`; use `Strict` when auth and navigation flows need no cross-site delivery. Permit `SameSite=None; Secure` only when a genuine cross-site OAuth/OIDC callback or federation flow requires it, with a short explicit expiration plus independent CSRF, `state`, and `nonce` checks (see `workflows/auth.md`). Never keep session or refresh tokens in `localStorage`/`sessionStorage` (XSS-exfiltratable).
  - **Machine/Mobile**: Bearer tokens are reserved for native apps, CLIs, and service accounts using `Authorization: Bearer <token>`.
- **Server-Side Signature Verification**:
  - Verify session tokens cryptographically on every request; never trust client state or unvalidated JWT payloads.
- **Single-Use Refresh & Family Revocation**:
  - Refresh tokens must rotate on every exchange via atomic conditional consumption. Concurrent exchange or replay of an already-used token lets at most one succeed; any failed consumption triggers immediate **Automatic Family Invalidation** of that family.
- **CSRF Defense on Ambient-Credential State Mutations**:
  - Cookie-authenticated state mutations (`POST`, `PUT`, `PATCH`, `DELETE`) must verify `Origin`/`Referer` headers or validate anti-CSRF tokens alongside `SameSite` cookies. Scope this to routes where the browser attaches the credential itself; bearer-token API calls and HMAC-signed webhooks are not CSRF-vulnerable (see `workflows/auth.md`).

---

## 2. Canonical Implementation Patterns

### Pattern A: Secure Session Cookie Helper

```typescript
export const SESSION_COOKIE = "app_session";

export function setSessionCookie(headers: Headers, token: string, isProd: boolean) {
  const parts = [`${SESSION_COOKIE}=${token}`, "Path=/", "Max-Age=604800", "HttpOnly", "SameSite=Lax"];
  if (isProd) parts.push("Secure");
  headers.append("Set-Cookie", parts.join("; "));
}
```

### Pattern B: Unified Route Guard

```typescript
export interface SessionPrincipal {
  userId: string;
  role: string;
  sessionId: string;
}

export async function authenticateRequest(
  cookieHeader: string | null,
  authHeader: string | null,
  verify: (raw: string) => Promise<SessionPrincipal | null>
): Promise<SessionPrincipal> {
  let token: string | null = null;
  if (authHeader?.startsWith("Bearer ")) {
    token = authHeader.slice(7).trim();
  } else if (cookieHeader) {
    const match = cookieHeader.match(new RegExp(`(?:^|; )${SESSION_COOKIE}=([^;]*)`));
    if (match) token = decodeURIComponent(match[1]);
  }
  if (!token) throw new Error("UNAUTHORIZED: Missing credentials");
  const principal = await verify(token);
  if (!principal) throw new Error("UNAUTHORIZED: Invalid or expired token");
  return principal;
}
```

### Pattern C: Refresh Token Rotation with Atomic Single-Use Consumption

```typescript
export type RotationResult =
  | { status: "success"; successorTokenId: string }
  | { status: "reuse_detected"; familyId: string }
  | { status: "family_revoked"; familyId: string }
  | { status: "not_found" };

export async function rotateRefreshToken(
  tokenId: string,
  store: {
    // Atomically consumes unused token and creates successor in a single transaction/CAS write
    consumeAndRotate: (tokenId: string) => Promise<RotationResult>;
    revokeFamily: (familyId: string) => Promise<void>;
  }
): Promise<string> {
  const result = await store.consumeAndRotate(tokenId);
  if (result.status === "not_found") throw new Error("UNAUTHORIZED: Unknown token");
  if (result.status === "family_revoked") throw new Error("UNAUTHORIZED: Token family is revoked");

  // Prior use triggers immediate family invalidation
  if (result.status === "reuse_detected") {
    await store.revokeFamily(result.familyId);
    throw new Error("SECURITY_ALERT: Token reuse detected; family revoked");
  }

  return result.successorTokenId;
}
```

> **Atomicity Invariant**: Consumption and successor creation must share one atomic transaction or conditional write (e.g. `UPDATE ... WHERE id = $1 AND used = false`); separate reads and writes let concurrent exchanges mint duplicate successors.

---

## 3. Framework Adaptations

- **Next.js**: Await `cookies()` in Server Components/Route Handlers; check sessions in middleware before rendering.
- **Express / Fastify**: Read `req.cookies`, verify, attach `req.user`; return 401 on failure.
- **Go / Python**: Go `http.Cookie{HttpOnly: true}`; FastAPI `Cookie(None)` + `Depends()`.

---

## 4. Anti-Patterns & Failure Modes

- **LocalStorage Tokens**: XSS exfiltration.
- **Client-Decoded Claims**: Trusting `jwt.decode()` client-side.
- **Unbounded Refresh Tokens**: No single-use rotation or revocation table.
- **Non-Atomic Token Exchange**: Separate await steps let concurrent exchanges mint multiple successors.
- **Silent Fallback to Guest**: Masking expiry as guest instead of 401.

---

## 5. Verification Checklist

- [ ] Auth cookies enforce `HttpOnly`, `Secure` (prod), and `SameSite=Lax` by default; `Strict` where flows allow; `None; Secure` only for required cross-site callbacks, with independent CSRF/`state`/`nonce`.
- [ ] No tokens stored in `localStorage`/`sessionStorage`.
- [ ] Rotation is atomic (single transaction or conditional write); concurrent exchanges cannot mint multiple successors, and reuse revokes the family.
- [ ] Protected endpoints reject invalid sessions with 401.
