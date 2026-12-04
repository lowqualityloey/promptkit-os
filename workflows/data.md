# Data Workflow (Database Modeling, Indexing Strategy & Multi-Tenant Isolation)

## Fast Shorthand
Trigger anytime with: `pk:data` (or `/pk-data`)

## Mission
Guide the developer through production-grade relational database design, schema modeling, indexing strategies, multi-tenant isolation (Row-Level Security where the engine supports it), transaction boundaries, and audit logging.

Prevent common data architecture failures: unindexed foreign keys, race conditions on concurrent writes, flawed soft-delete constraints, and multi-tenant security leaks.

---

## Preconditions
- Developer is designing a new entity, data model, relational schema, or database migration.
- Schema and migration work is Level 2 (Controlled): a canonical Task Record at `docs/tasks/<task-id>.md` is required before implementation (see `workflows/route.md`).
- Target storage directory: `./docs/data/` in the host project.
- Access to `templates/data-model-spec.md`.

---

## Core Data Engineering Pillars

The project's **actual production database engine is authoritative**. Guidance below that follows PostgreSQL / Supabase conventions (foreign-key B-Tree indexes, Row-Level Security policies, and JSONB semantics) is conditional on that engine; when the project runs MySQL, SQLite, or another relational engine, apply that engine's native constraints, indexes, locking model, and isolation mechanisms instead of assuming PostgreSQL. Do not claim a PostgreSQL-only control (such as RLS) exists on an engine that does not implement it.

### 1. Primary Keys and Relational Invariants
- **Primary Key Selection** — choose by requirement, because chronological ordering and identifier opacity are different properties:
  - **Time-sortable / B-Tree locality**: for high-write, range-scanned tables, prefer **UUIDv7** or **ULID**. Their leading timestamp bits keep inserts near the index tail, avoiding the page fragmentation random **UUIDv4** causes, while remaining distributed and practically collision-resistant (collision probability is negligible, not zero).
  - **Opaque, non-sequential client-exposed IDs**: **CUID2** is deliberately *not* k-sortable — it hashes its inputs to keep identifiers opaque and prevent leaking creation time — so do not use it for chronological ordering. Pair it with an indexed `created_at` column when time-ordered reads are required.
  - **Internal append-only tables**: use the engine-native identity/autoincrement column (`BIGINT GENERATED ALWAYS AS IDENTITY` on PostgreSQL; `BIGINT AUTO_INCREMENT` on MySQL; `INTEGER PRIMARY KEY AUTOINCREMENT` on SQLite) where identifiers are never exposed to clients.
- **Foreign Key Constraints and Cascade Rules**:
  - Never omit foreign key constraints.
  - Default to `ON DELETE RESTRICT` for financial, user, and critical parent records to prevent accidental cascading data wipes.
  - Use `ON DELETE CASCADE` only for strictly owned child entities (for example, deleting a `Workspace` cascades to its `WorkspaceMembers`).
- **Domain Check Constraints**:
  - Enforce business invariants at the database layer, not solely in application code:
    ```sql
    CONSTRAINT check_positive_price CHECK (price_cents >= 0),
    CONSTRAINT check_valid_percentage CHECK (discount_percent BETWEEN 0 AND 100)
    ```

---

### 2. Indexing Strategy and Query Optimization
Indexes accelerate reads at the cost of write latency and disk memory. Every index must satisfy a specific query pattern:

1. **Foreign Key Indexing**:
   - **PostgreSQL / Supabase only**: foreign key columns are **not** indexed by default, so add explicit B-Tree indexes on foreign key columns (`user_id`, `workspace_id`, `organization_id`) to prevent table scans during JOINs and cascade checks. Confirm the production engine's default behavior first: MySQL/InnoDB and some other engines create supporting indexes automatically, while SQLite needs an explicit `CREATE INDEX` when no other index covers the foreign key. Do not add a duplicate index merely because PostgreSQL would require one.
2. **Composite Index Column Ordering (ESR Rule)**:
   - When building compound indexes for queries with multiple clauses, arrange columns in this order:
     1. **Equality (`=`)** columns first.
     2. **Sort (`ORDER BY`)** columns second.
     3. **Range (`>`, `<`, `BETWEEN`)** columns last.
   - Example: For `WHERE workspace_id = $1 AND status = 'ACTIVE' ORDER BY created_at DESC`:
     ```sql
     CREATE INDEX idx_tasks_workspace_status_created 
     ON tasks (workspace_id, status, created_at DESC);
     ```
3. **Covering Indexes (`INCLUDE`)** — **PostgreSQL / SQL Server dialect**:
   - For frequent high-throughput reads, include projection columns to enable Index-Only Scans:
     ```sql
     -- PostgreSQL (also SQL Server, spelled INCLUDE) — appends payload columns to the B-Tree leaf
     CREATE INDEX idx_users_email_covering 
     ON users (email) INCLUDE (id, role, password_hash);
     ```
   - **MySQL / SQLite have no `INCLUDE` clause**: append the projection columns to the index key instead (`ON users (email, id, role, password_hash)` on MySQL; SQLite gains the `COVERING INDEX` plan from the same key-only form). The extra key columns widen the index and join conditions must still lead, so prefer it only when the read path dominates.
4. **Partial / Filtered Indexes** — **PostgreSQL / SQLite dialect**:
   - Save disk space and memory by indexing only the active subset of a table:
     ```sql
     -- PostgreSQL (also SQLite, which supports the same partial-index form)
     CREATE INDEX idx_orders_unprocessed 
     ON orders (created_at) WHERE status IN ('PENDING', 'PROCESSING');
     ```
   - **MySQL has no filtered indexes**: use a composite index whose leading column is the state discriminator (`ON orders (status, created_at)`) and keep the `WHERE` clause in the query so the range stays usable.

---

### 3. Multi-Tenant Isolation (RLS on PostgreSQL / Supabase)
**PostgreSQL / Supabase only**: enforce tenancy guarantees at the database engine level with native Row-Level Security (RLS). On MySQL, SQLite, or another engine without native RLS, enforce tenant isolation with engine-appropriate equivalents — mandatory tenant predicates in every repository query, tenant-scoped views or composite keys, and application-level authorization checks — and do not describe those checks as Row-Level Security.

1. **Explicit Tenancy Column**:
   - Every tenant-scoped table must include an immutable `workspace_id` or `tenant_id` column.
2. **Enable Row-Level Security**:
   ```sql
   ALTER TABLE documents ENABLE ROW LEVEL SECURITY;
   ALTER TABLE documents FORCE ROW LEVEL SECURITY;
   ```
3. **Defense-in-Depth Policies**:
   - Structure policies to read user tenancy from validated session claims rather than client-supplied inputs:
     ```sql
     -- Supabase / Postgres RLS policy pattern.
     -- auth.uid() is Supabase Auth ONLY: on plain PostgreSQL replace it with a
     -- per-transaction session setting such as current_setting('app.current_user_id')::uuid.
     CREATE POLICY "Users can only read documents in their workspace"
     ON documents FOR SELECT
     USING (
       workspace_id IN (
         SELECT workspace_id FROM workspace_members 
         WHERE user_id = auth.uid()
       )
     );

     CREATE POLICY "Users can only insert documents into their workspace"
     ON documents FOR INSERT
     WITH CHECK (
       workspace_id IN (
         SELECT workspace_id FROM workspace_members 
         WHERE user_id = auth.uid() AND role IN ('ADMIN', 'EDITOR')
       )
     );
     ```
4. **Security Definer Function Precautions**:
   - Set an explicit `search_path` on all `SECURITY DEFINER` functions to prevent search-path hijacking:
     ```sql
     CREATE FUNCTION get_user_workspace() 
     RETURNS uuid LANGUAGE sql SECURITY DEFINER 
     SET search_path = public, pg_temp AS $$ ... $$;
     ```

---

### 4. Transaction Boundaries and Concurrency Control
1. **Explicit Transaction Blocks**:
   - Any business operation that alters more than one row or table must run within an atomic transaction.
2. **Preventing Race Conditions**:
   - **Pessimistic Locking (PostgreSQL / MySQL)**: When modifying inventory, balances, or single-seat claims, lock the target row before writing:
     ```sql
     SELECT * FROM accounts WHERE id = $1 FOR UPDATE;
     ```
     On engines without row-level locking (for example SQLite), use that engine's transaction and serialization mechanism instead.
   - **Optimistic Concurrency**: For document editing and collaborative records, use a version integer:
     ```sql
     UPDATE documents 
     SET content = $1, version = version + 1 
     WHERE id = $2 AND version = $3;
     ```
     If rows affected is 0, reject with a 409 Conflict.

---

### 5. Auditability and Deletion Semantics
1. **Standard Audit Columns** (engine-native types shown side by side; the PostgreSQL forms are not portable):
   - Every mutable table must include:
     - `created_at` — PostgreSQL/Supabase: `TIMESTAMPTZ NOT NULL DEFAULT NOW()`; MySQL: `TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP`; SQLite: `TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now'))`
     - `updated_at` — same type and default as `created_at`, refreshed by the application or an engine trigger
     - `created_by` — PostgreSQL/Supabase: `UUID REFERENCES users(id)`; MySQL/SQLite: `CHAR(36)` or the engine-native integer key of your users table (if applicable)
2. **Soft-Delete vs Tombstoning vs Hard Delete**:
   - **Soft-Delete (`deleted_at` null until deletion; same type as `created_at`)**:
     - *Caution*: Soft-deletes break standard unique constraints. A `UNIQUE` index only constrains the rows it can see, so the uniqueness rule must apply to live rows alone — via a partial unique index on **PostgreSQL / SQLite**, or a generated discriminator column on **MySQL 8.0+ / 8.4 LTS**:
       ```sql
       -- PostgreSQL (also SQLite): partial unique index
       CREATE UNIQUE INDEX uq_users_workspace_email 
       ON users (workspace_id, email) WHERE deleted_at IS NULL;
       ```

       MySQL has no filtered indexes, and a `UNIQUE` index permits multiple `NULL` values. The discriminator must therefore be **non-`NULL` while the row is live and `NULL` once it is deleted** — the inverse of "keep it `NULL` while live", which would admit duplicate active rows:

       ```sql
       -- MySQL 8.0+ / 8.4 LTS: 1 while live, NULL when deleted
       ALTER TABLE users
         ADD COLUMN is_active TINYINT
           GENERATED ALWAYS AS (IF(deleted_at IS NULL, 1, NULL)) STORED,
         ADD UNIQUE KEY uq_users_workspace_email (workspace_id, email, is_active);
       ```

     - The guarantee holds only while the key columns (`workspace_id`, `email`) are `NOT NULL`. Email equality follows the column's collation plus the application's normalization rules, so verify the intended case sensitivity in a test instead of assuming it.
     - Validate against the project's actual supported MySQL version (8.0+ / 8.4 LTS — not the EOL 5.7 series) rather than an engine the deployment does not run.
     - Make the host project's real-engine suite (§6, Pillar 6) prove three cases: a duplicate **active** row is rejected under the intended case sensitivity, a deleted record's email can be re-created, and multiple historical deleted rows may coexist.
   - **Tombstoning / Status State Machine**:
     - Prefer explicit domain statuses (`ACTIVE`, `SUSPENDED`, `ARCHIVED`) over generic boolean deletion flags.
   - **Compliance Purges**:
     - For GDPR / CCPA right-to-be-forgotten requests, perform explicit hard deletions or cryptographic shredding of PII columns.

---

### 6. Real-Engine Testing vs In-Memory Blind Spots
- **Test Against the Production Engine & Keep Project-Scoped Isolation**:
  - Run database integration tests against a real instance of the project's actual production engine (PostgreSQL, MySQL, SQLite, or another relational engine), using Docker, Testcontainers, or a project-scoped `./docker-compose.yml`.
  - Never substitute in-memory SQLite for a PostgreSQL or MySQL project: it changes row-level locking semantics (`FOR UPDATE`), JSON/JSONB behavior, composite-index behavior, and Row-Level Security availability.
  - A SQLite project may test against real SQLite only when SQLite is genuinely its production engine; it is not a stand-in for a different engine.
  - **Database Harness Isolation**: Database verification harnesses must always use dedicated project-scoped database containers (e.g. `project-db` instances). Agents must never attach to or run destructive queries against foreign project containers or credentials.

---

## Workflow Steps

### Step 1: Ingest Requirements and Map Entities
1. Identify all core entities, their domain boundaries, and relationship cardinality (1:1, 1:N, N:M).
2. Clarify tenancy model: Single-tenant, shared database with column tenancy, or schema-per-tenant.

### Step 2: Draft Schema and Invariants
1. Write table definitions with explicit types, nullability, default values, and foreign keys.
2. Define check constraints for numerical, date, and status ranges.

### Step 3: Design Indexes Against Target Access Patterns
1. List the critical query read paths and sort operations.
2. Formulate composite and partial indexes following the Equality-Sort-Range (ESR) rule.
3. Verify that every foreign key has the index its production engine requires (explicit B-Tree on PostgreSQL / Supabase; confirm automatic or explicit coverage on MySQL / SQLite).

### Step 4: Specify Security and Tenancy Policies
1. On PostgreSQL / Supabase, write explicit RLS policies for `SELECT`, `INSERT`, `UPDATE`, and `DELETE`; on engines without RLS, document the equivalent tenant predicates, views, or composite keys.
2. Define role permissions and access hierarchies.

### Step 5: Document Rollback and Seeding Strategy
1. Provide deterministic seed data for local development.
2. Detail Expand-Contract rollback procedures in the event of failure following the phased policy: Expand → migrate/backfill → compatibility period → verify consumers → Contract (where removal of deprecated columns or tables occurs only after verified consumer migration and rollback assessment). This phased policy governs live or compatibility-sensitive data, consistent with `workflows/plan.md` and `workflows/ship.md`; one-shot, disposable, or pre-deployment changes may skip Expand-Contract with a documented rationale.
3. Record the seed dataset reference and the rollback plan in the Step 6 specification artifact — neither has any other destination.

### Step 6: Generate Data Specification Artifact
1. Use `templates/data-model-spec.md`.
2. Save specification to `./docs/data/YYYY-MM-DD-data-<subsystem>.md`.

---

## Anti-Patterns to Avoid

| Anti-Pattern | Risk | Remedy |
| :--- | :--- | :--- |
| **Unindexed Foreign Keys** | Full table scans during JOINs and parent deletions. | Confirm the production engine's foreign-key index behavior; add an explicit B-Tree index only where that engine does not create one (PostgreSQL / Supabase do not by default). |
| **Naive Soft-Deletes** | Collisions with unique constraints on re-created records. | On PostgreSQL / SQLite use a partial unique index with `WHERE deleted_at IS NULL`; on MySQL 8.0+ add a generated discriminator that is non-`NULL` while live and `NULL` when deleted to the unique key, with `NOT NULL` key columns. |
| **PostgreSQL JSONB Dumping** | Bypasses schema constraints, indexability, and relational integrity. | Normalize relational data; reserve JSONB for truly polymorphic attributes. |
| **In-Memory SQLite Testing** | False confidence in CI; hides concurrency, JSON, index, and RLS behavior that the production engine would expose. | Test against a real instance of the project's actual production engine via Docker or Testcontainers; do not substitute SQLite for PostgreSQL or MySQL. |
| **Implicit Read-Modify-Write** | Concurrency race conditions resulting in negative balances or double bookings. | Use atomic SQL updates, or explicit `FOR UPDATE` row locks on engines that support them. |
| **Cross-Project DB Sharing** | Risk of destructive queries against foreign project databases. | Enforce project-scoped database containers (`project-db`). |

---

## Completion Criteria
- Comprehensive data spec generated in `./docs/data/`.
- All foreign keys indexed according to the production engine's defaults, and cascade rules explicit.
- Tenant-isolation policies documented with verifiable, engine-native mechanisms (RLS SQL on PostgreSQL / Supabase; equivalent predicates, views, or composite keys elsewhere).
- Migration rollback plan and a real production-engine test harness defined.
- **Dual-Compatible Telemetry Status Card**: Conclude with a 3-line telemetry status card (`> 📊 **Milestone**: ... \n> 🎯 **Active**: ... \n> 🟢 **Quality Gate**: ...`). Add a `> [!TIP]` recommending downstream implementation or verification only when no higher-priority `[!IMPORTANT]` or `[!WARNING]` halt is active. When multiple next steps exist, invoke native interactive selection tools (e.g. `ask_question`) as your final tool call with Option 1 `(Recommended)` so the developer can navigate with arrow keys and confirm with `Enter`. If PROMPTKIT.md declares `status-cards: off`, skip the decorative card; halts still fire. Bounded to closed-set operational choices: for open intent questions (MVP scope, architecture direction, auth or deployment needs), ask in the context window instead — see the Picker routing rule in `workflows/plan.md`.
