# API Workflow (Frontend-Backend Contracts & Error Envelopes)

For long-lived bidirectional connections, load [`docs/recipes/websocket-realtime.md`](../docs/recipes/websocket-realtime.md) before designing the handshake, subscription, and disconnect lifecycle.

## Fast Shorthand
Trigger anytime with: `pk:api` (or `/pk-api`)

## Mission
Guide the developer through designing clean, robust, type-safe API contracts across the frontend-backend seam.

Eliminate the leading causes of API integration friction: inconsistent error shapes, unhandled network edge cases, brittle status code usage, missing mutation idempotency, and manually duplicated type definitions.

---

## Preconditions
- Developer is designing an API endpoint, tRPC router, Next.js Server Action, or webhook handler.
- Additive or otherwise non-breaking public contract work is Level 2 (Controlled) and requires a canonical Task Record at `docs/tasks/<task-id>.md` before implementation. Breaking or release-coupled contract work is Level 3 (Release-Critical) and also requires release candidate evaluation and human approval (see `workflows/route.md`).
- Target storage directory: `./docs/api/` in the host project.
- Access to `templates/api-contract-spec.md`.
- Recipes: see `docs/recipes/form-mutations.md` for mutation envelopes and optimistic rollbacks; `docs/recipes/webhook-idempotency.md` for webhook ingestion and HMAC validation; `docs/recipes/llm-feature.md` for instruction-channel isolation and split 429/5xx retry policy.

---

## Core API Contract Pillars

### 1. Protocol Conventions and HTTP Semantics
- **Resource-Oriented Routes**:
  - Use plural nouns for resource collections: `/api/v1/workspaces`, `/api/v1/workspaces/:id/members`.
  - Use sub-resources for nested relations: `/api/v1/workspaces/:id/documents`.
  - Use explicit verb actions only when an operation does not map cleanly to CRUD: `/api/v1/orders/:id/cancel`.
- **HTTP Method Precision**:
  - `GET`: Safe and idempotent read operations. Never mutates server state.
  - `POST`: Non-idempotent resource creation or procedural action dispatch.
  - `PATCH`: Partial updates containing only the modified fields.
  - `PUT`: Complete idempotent resource replacement.
  - `DELETE`: Resource removal. Subsequent requests return 204 or 404.
- **Accurate Status Codes**:
  - `200 OK`: Successful read or update returning payload.
  - `201 Created`: Successful resource creation (include `Location` header where appropriate).
  - `204 No Content`: Successful mutation returning no payload (typical for `DELETE`).
  - `400 Bad Request`: Malformed JSON or syntax failure.
  - `401 Unauthorized`: Missing or invalid authentication token/session.
  - `403 Forbidden`: Authenticated user lacks permission for this action.
  - `404 Not Found`: Resource does not exist (or concealed for privacy).
  - `409 Conflict`: Business invariant or optimistic concurrency violation.
  - `422 Unprocessable Entity`: Semantic validation failure (e.g. Zod schema errors).
  - `429 Too Many Requests`: Rate limit exceeded (include `Retry-After` header).
  - `500 Internal Server Error`: Unhandled crash; never leak stack traces to client.

---

### 2. The Unified Error Envelope
Never return ad-hoc strings or inconsistent error formats. All applicable `4xx` and `5xx` error responses must adhere to a strict, parseable error structure; this envelope does not apply to `3xx` redirects or `304 Not Modified`, which carry no error body (see `docs/recipes/form-mutations.md` for Standard Action Envelopes and optimistic rollbacks):

```json
{
  "error": {
    "code": "WORKSPACE_LIMIT_EXCEEDED",
    "message": "This organization has reached its limit of 5 active workspaces.",
    "details": {
      "limit": 5,
      "current": 5,
      "upgradeUrl": "/billing/plans"
    },
    "requestId": "req_01h8x4v9b2c3"
  }
}
```

#### Why Machine-Readable Error Codes Matter:
- Frontend code must **never** inspect human-readable `message` strings to control UI state (such strings change for i18n or copy polish).
- Frontend logic switches programmatically on `error.code`:
  ```typescript
  if (error.code === 'WORKSPACE_LIMIT_EXCEEDED') {
    openUpgradeModal(error.details.upgradeUrl);
  }
  ```

---

### 3. Pagination, Filtering, and Sorting
1. **Cursor-Based Pagination (Default for Feeds & Large Datasets)**:
   - Paginate on a **deterministic total order** with a stable, unique tie-breaker: `(createdAt, id)` for time-ordered feeds, never `createdAt` alone. The cursor is an opaque token that encodes the **full ordering tuple** of the last row returned:
     ```typescript
     // ORDER BY created_at DESC, id DESC
     // Cursor payload: { createdAt: "2026-01-01T00:00:00Z", id: "doc_01h8x4v..." }
     // GET /api/v1/documents?limit=25&cursor=eyJjcmVhdGVkQXQiOi...
     //
     // Next page: WHERE (created_at, id) < ($cursorCreatedAt, $cursorId)
     // Response Payload
     {
       "data": [ ... ],
       "pagination": { "limit": 25, "hasMore": true, "nextCursor": "eyJjcmVhdGVkQXQiOi..." }
     }
     ```
   - **Equal timestamps are the failure mode**: a non-unique sort key makes the order non-deterministic, so rows sharing a millisecond are skipped or returned twice at page boundaries. Encoding `id` in the cursor keeps the order total and the sequence stable while new rows are inserted.
2. **Offset-Based Pagination**:
   - Use `page` and `pageSize` strictly for traditional administrative tables requiring page number navigation.
3. **Structured Query Filters & Sorters**:
   - Keep sort params explicit: `?sort=-createdAt,title` (minus sign denotes descending order).
   - Namespace filters: `?filter[status]=ACTIVE&filter[role]=ADMIN`.

---

### 4. Mutation Idempotency
For non-idempotent or high-retry-risk mutations where a network retry can duplicate a harmful side effect (such as payment charges, account promotions, or bulk dispatches). Do not blanket-require idempotency keys on naturally idempotent reads or mutations that are safe to repeat:

1. **Client Header**:
   - Require an `Idempotency-Key` header (UUIDv4) on mutation requests that need idempotent retry protection.
2. **Server Idempotency Protocol**:
   - Store incoming idempotency keys in the project's atomic persistence store (for example Redis, PostgreSQL, or an equivalent) with an atomic lock and a bounded TTL (24 hours is a common default).
   - If the key is currently processing, return `409 Conflict` or queue.
   - Once completed, cache the HTTP status code and response payload against the key.
   - When a duplicate request arrives with the same key, return the cached response immediately without re-executing the business action.
   - For webhook signature validation and idempotency ledgers, see `docs/recipes/webhook-idempotency.md`.

---

### 5. Type Generation and Single Source of Truth
Avoid writing separate, unlinked TypeScript interfaces on the frontend and backend:
- **Option A (Fullstack TypeScript / tRPC)**:
  - Export backend routers directly; frontend imports inferred types with zero generation step.
- **Option B (Next.js Server Actions with Zod)**:
  - Define Zod action input and output schemas in a shared library file; use `z.infer` on both client and server.
- **Option C (REST / OpenAPI)**:
  - Decorate routes or schemas to produce an OpenAPI 3.1 specification.
  - Run code generators (`openapi-typescript`, `orval`) to generate typed fetch clients automatically during CI.

---

## Workflow Steps

### Step 1: Define API Objectives and Endpoint Contracts
1. Determine HTTP method, URL pattern, and authentication requirement.
2. Draft request parameters (Path, Query, and Body) with strict validation schemas (e.g. Zod, Pydantic, ArkType, or OpenAPI/JSON Schema).

### Step 2: Define Success Responses and Pagination
1. Formulate the success payload structure.
2. If returning a list, select cursor or offset pagination and specify page metadata.

### Step 3: Map the Complete Error Code Catalog
1. Enumerate every expected failure condition (unauthorized, not found, rate limited, business invariant violated).
2. Assign each failure a unique uppercase `ERROR_CODE` and corresponding HTTP status code.

### Step 4: Specify Idempotency and Rate-Limiting Constraints
1. Determine whether the mutation is non-idempotent or high-retry-risk enough to require an `Idempotency-Key` header; naturally idempotent operations do not need one.
2. Set rate-limit window and maximum allowed requests.

### Step 5: Generate API Specification Artifact
1. Use `<kit>/templates/api-contract-spec.md`.
2. Save specification to `./docs/api/YYYY-MM-DD-api-<endpoint-name>.md`.

---

## Anti-Patterns to Avoid

| Anti-Pattern | Risk | Remedy |
| :--- | :--- | :--- |
| **Parsing Error Message Strings** | UI breaks when human error copy is revised. | Always provide machine-readable `error.code` identifiers. |
| **200 OK for Errors** | Bypasses HTTP caching, load balancer monitoring, and client error interceptors. | Return accurate 4xx and 5xx status codes. |
| **Naive Offset Pagination** | Data drift and skipped rows during dynamic collection updates. | Use cursor-based pagination for high-velocity collections. |
| **Missing Mutation Idempotency** | Double charges or duplicate emails during network retries. | Require and enforce `Idempotency-Key` headers on non-idempotent or high-retry-risk mutations where duplicate execution causes harm. |
| **Hand-Maintained Client Types** | Frontend and backend types drift out of sync silently. | Generate types automatically from validation schemas or OpenAPI specs. |

---

## Completion Criteria
- Comprehensive API contract generated in `./docs/api/`.
- Strict request and response validation schemas documented.
- Complete machine-readable error dictionary established.
- Pagination model, idempotency rules, and rate limits defined.
- Close the turn with the Dual-Compatible Telemetry Status Card ([`protocols/telemetry-cards.md`](../protocols/telemetry-cards.md)) when enabled (`status-cards: off` suppresses it; halts still fire).
