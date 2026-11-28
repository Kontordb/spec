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

- **IR.** A typed, versioned query representation. Every front-end compiles
  to it. Policy and key requirements are attached in the IR, so no front-end
  can bypass them.
- **SQL first.** A strict, documented subset of SQL:2023, including SQL/PGQ
  for graph patterns and JSON operators, grown over time.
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

**Key partitioning is explicit in schema (D-46):**

```sql
CREATE TABLE orders (
  id        UUID PRIMARY KEY,
  customer  UUID,
  region    TEXT,
  amount    DECIMAL
) SEALED BY (region)            -- one key per region: region-level read access
  SEALED BY SUBJECT (customer); -- per-subject keys: erasure per customer
```

Policies that align with a partition are **sealed** (cryptographically
enforced). Others are labeled **advisory** (honest clients only) or
**delegate-enforced** (a delegate evaluates them), and tooling shows the label.
Syntax is illustrative; see Q-5.2.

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

## 5. Open questions

- Q-5.1: The initial SQL subset.
- Q-5.2: Schema syntax for key partitioning, keyspace mode (`serializable` or
  `mergeable`), retention, and ORAM.
- Q-5.3: Wire format and stability guarantees for the IR (could it be a
  public, versioned interface?).
- Q-5.4: Release order among the client libraries.

## 6. Client libraries (D-20)

Rust first, then Python, TypeScript/JS, Swift, Kotlin, and Go. All are thin
bindings over the single Rust engine, so security fixes land once:

| Language | Binding |
|----------|---------|
| Python, Swift, Kotlin | UniFFI |
| TypeScript/JS | Engine compiled to WASM (browser, Node, Deno) |
| Go | C ABI via cgo |
