# 05 — Data Models, Query Language, and IR

Status: **Draft**. Query structure decided (D-19, D-20).

## 1. Multi-model on one substrate (D-2)

All models are layers over the encrypted ordered key-value substrate:

| Model | Layer |
|-------|-------|
| Key-value | Native |
| Relational | Rows as ordered keys; secondary indexes as KV ranges |
| Document | Documents with path-indexed secondary indexes |
| Graph | Adjacency lists as KV ranges; edge and property indexes |
| Time-series | Time-partitioned keys with compressed column pages |
| Vector | ANN index (HNSW- or DiskANN-style) stored as encrypted pages |

Large analytic scans and vector search are fetch-heavy when executed on a
client. Local replicas and delegates
([01](01-architecture-trust-and-keys.md) §4) are the intended answer.

## 2. One secure IR, several front-ends

```
SQL:2023 (incl. SQL/PGQ, JSON) ─┐
Typed client builders ──────────┼──► Kontor IR ──► planner ──► executor
(later) GQL / document API ─────┘        ▲
                                         └── policy, encryption, and key
                                             requirements attached here
```

- **IR (D-60).** A typed, **public**, versioned query representation with
  compatibility guarantees, so third parties can build front-ends and tools
  and the security boundary can be audited. Every front-end compiles
  to it. Policy and key requirements are attached in the IR, so no front-end
  can bypass them.
- **SQL first (D-59).** A strict, documented subset of SQL:2023 covering core
  relational (joins, aggregates, subqueries, recursive CTEs, window
  functions, constraints), JSON (type, path queries, `JSON_TABLE`), graph
  (SQL/PGQ property graphs and `MATCH`), plus Kontor extensions for
  time-series bucketing and vector nearest-neighbor search until standard
  syntax exists.
- **Typed client builders.** Construct IR directly, with no string building
  and parameters always bound, so injection is impossible by construction.
- **Later front-ends.** GQL (ISO/IEC 39075) and a document-style API.
- **Optimizer safety.** Every rewrite must preserve policy annotations. This
  is property-tested in simulation ([06](06-engineering-and-correctness.md)).

## 3. Where policy is actually enforced

In the client-executes model, the IR's policy layer is **defense in depth for
honest clients**, not the security boundary against a malicious one. The real
boundaries are:

| Operation | Boundary |
|-----------|----------|
| Read | Possession of keys. Row and field security must map to key partitions. |
| Write | Storage nodes verify signatures and capability chains on every write. |
| Policies not expressible as keys | Only enforceable by a delegate that evaluates them on the client's behalf. |

**Key partitioning is explicit in schema (D-46).** Each sealed partition is
its own tree with its own keys and write capability (D-117). Policies that align with a
partition are **sealed** (cryptographically enforced). Any other policy must
be explicitly marked **advisory** (honest clients only) or **delegated** (a
delegate evaluates it). See §6 for syntax.

## 4. Extensions: WASM (D-34, D-35)

- User-defined functions, custom index types, and triggers are WebAssembly
  modules.
- **Approval (D-35).** An extension must be signed by its author, approved by
  a domain admin (or a threshold of admins), and pinned by hash. Its granted
  capabilities are listed with the approval, which is recorded in the audit
  log.
- **Capabilities (D-39).** Pure compute by default. Each of the
  following needs an explicit grant: reading other keyspaces (limited to the
  invoking principal's keys), writing (signed as the invoking principal plus
  the extension hash), and network access (per host).
- They run in the client engine (or a delegate), where plaintext lives.
- They are sandboxed with explicit capabilities, plus fuel (CPU) and memory
  limits.
- They are portable to every platform Kontor runs on.

## 5. Client libraries (D-20)

Rust first; then Python, TypeScript/JS, Swift, Kotlin, and Go **ship
together (D-61)**. All are thin bindings over the single Rust engine, so
security fixes land once:

| Language | Binding |
|----------|---------|
| Python, Swift, Kotlin | UniFFI |
| TypeScript/JS | Engine compiled to WASM (browser, Node, Deno) |
| Go | C ABI via cgo |

## 6. Schema language (D-77 to D-83)

All forms compile to the same IR (D-19). Keywords are illustrative until the
grammar is written; the structure is decided.

### 6.1 Keyspaces are SQL schemas (D-77)

A keyspace is a SQL schema. Tables inside it inherit its mode, retention,
and access mode.

```sql
CREATE KEYSPACE billing
  MODE SERIALIZABLE          -- or MERGEABLE (D-12)
  RETENTION FOREVER;         -- default (D-17)

CREATE KEYSPACE medical
  MODE SERIALIZABLE
  ACCESS OBLIVIOUS;          -- oblivious reads (PIR) for the whole keyspace (D-80, D-158)
```

### 6.2 Sealing: inline or separate (D-78)

Both forms are supported and are equivalent.

```sql
-- Inline
CREATE TABLE billing.orders (
  id       UUID PRIMARY KEY,
  customer UUID,
  region   TEXT,
  amount   DECIMAL
)
SEALED BY (region)
SEALED BY SUBJECT (customer);

-- Separate
CREATE TABLE billing.orders (...);
SEAL billing.orders BY (region);
SEAL billing.orders BY SUBJECT (customer);
```

### 6.3 Resealing is a migration (D-81)

Changing sealing on a table that holds data starts a background re-keying:
pages are re-encrypted under the new partition keys, the old keys are
shredded when it completes, and the change is recorded in the audit log.

```sql
SEAL billing.orders BY (region, tier);
```

### 6.4 Policies that keys cannot enforce (D-79)

A schema is rejected unless every non-sealed policy is explicitly marked
`ADVISORY` or `DELEGATED`. There are no silently weak rules.

```sql
CREATE POLICY own_rows
  ON billing.orders
  FOR SELECT
  USING (owner = current_principal())
  ADVISORY;
```

### 6.5 Retention (D-82)

The keyspace sets the default. A table may shorten it only if marked
`NONCRITICAL`.

```sql
CREATE KEYSPACE app RETENTION FOREVER;

CREATE TABLE app.sessions (...)
  NONCRITICAL
  RETENTION 30 DAYS;
```

Policy floors (D-23) set by a parent domain bound what retention a child may
choose.

### 6.6 Mergeable keyspaces use CRDT column types (D-83)

In a `MERGEABLE` keyspace, every column must use an explicit merge type;
plain types are rejected, so merge behavior is always intentional.

```sql
CREATE KEYSPACE notes MODE MERGEABLE;

CREATE TABLE notes.doc (
  id    UUID PRIMARY KEY,
  title LWW_REGISTER<TEXT>,
  body  TEXT_SEQUENCE,
  tags  OR_SET<TEXT>,
  views COUNTER
);
```

## 7. IR encoding and compatibility (D-84 to D-87)

- **Encoding (D-84).** Deterministic CBOR (RFC 8949 core deterministic
  encoding), with the schema written in CDDL (RFC 8610). Every query has
  exactly one canonical byte form, so IR can be hashed and signed. Decoders
  reject non-canonical input.
- **Compatibility (D-85).** From 1.0:
  - *Backward, N-2:* a delegate or validator accepts IR from clients up to
    two major versions older.
  - *Forward, N+1 by negotiation:* a newer client negotiates down to the
    peer's version; if the query needs a feature the peer lacks, it fails
    with an explicit error rather than being misinterpreted.
  - Versions leaving the window get a deprecation warning one major
    version ahead of removal.
- **Signed delegated queries (D-86).** IR sent to a delegate or validator is
  signed by the client (hybrid signature, D-32), together with the values
  of its parameters, the domain and the delegate it is for, the signing
  time and a random nonce. The delegate verifies all of them before
  executing: it runs a request only for itself, in its domain, within five
  minutes of signing, and once (it remembers nonces for those five minutes,
  and refuses requests signed before it started). The request's hash is
  recorded in the audit log, so every delegated query, with its values, is
  attributable.
- **Text form (D-87).** A human-readable text form converts losslessly to
  and from the binary encoding. It is used for debugging, `EXPLAIN`, audit
  review, and tests.

```
(select
  (scan billing.orders (sealed region))
  (filter (> amount 100))
  (project id amount))
```

## 8. Open questions

None outstanding.
