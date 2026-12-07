# 17 — M2 Implementation Plan (1.0)

Status: **Draft**. Implements milestone M2 from
[07](07-phasing-and-milestones.md) §4, which is Kontor 1.0 (D-63): a
complete, secure, multi-model single node on every first-release platform,
with every client library. Builds on the M1 code in
[`Kontordb/kontor`](https://github.com/Kontordb/kontor) (v0.1.0) and keeps
the setup, CI checks and Defended Rust rules of [13](13-m0-plan.md) and
[15](15-m1-plan.md).

## 1. Starting point

M1 delivers one untrusted storage node, witnesses, domains with MLS groups,
recovery, retention, shredding, the audit log, and a strict subset of SQL
over five column types (`BOOLEAN`, `INT`, `TEXT`, `BYTES`, `UUID`), used
from the `kontor` program and from Rust on Linux and macOS. The IR is a
draft held as Rust values, with no canonical encoding. Formats change
without migration. [15](15-m1-plan.md) §9 records what was built and its
limits.

M2 completes the query language and its models, freezes the formats, adds
offline writes, delegation and extensions, and takes the engine to five
more languages and four more platforms.

## 2. Release decisions

Made by the project owner on 2026-12-06:

- **D-250.** M2 is built in full, as [07](07-phasing-and-milestones.md) §4
  lists it. Nothing in it moves to 1.x.
- **D-251.** M2 builds are published as `1.0.0-rc.N` release candidates,
  each after an AI red-team round (D-243). The tag `1.0.0` waits for the
  external audit that ends M2, including the audit of the pinned
  post-quantum library (D-101). Release candidates freeze the formats: from
  `rc.1` on, a later candidate reads what an earlier one wrote.
- **D-252.** Every first-release platform runs natively in CI on every push:
  Linux (x86-64 and ARM64), macOS, Windows, the iOS simulator, an Android
  emulator, and headless browsers.
- **D-253.** Packages for each language are attached to the GitHub release,
  not published to public registries, until the name has been cleared
  (trademark search, see the brand guide in the code repository).

## 3. Workspace additions

| Crate | `std`? | Purpose | Decisions |
|-------|--------|---------|-----------|
| `kontor-value` | `no_std` | Typed values, their order-preserving key encoding and row encoding; split from `kontor-query` | D-59 |
| `kontor-json` | `no_std` | JSON values, SQL/JSON path language, `JSON_TABLE` | D-59 |
| `kontor-vector` | `no_std` | Vector type, distances, the ANN index over encrypted pages | D-59 |
| `kontor-ext` | `no_std` | WASM extension host: approval, pinning, capabilities, fuel and memory limits | D-34, D-35, D-39 |
| `kontor` | `std` | The stable Rust client API: one facade over client, host and transport | D-20 |
| `kontor-ffi` | `std` | The C ABI (for Go) and the UniFFI interface (for Python, Swift and Kotlin) | D-20, D-61 |
| `kontor-web` | `no_std` + `wasm-bindgen` | The engine for browsers, Node and Deno: OPFS and IndexedDB block stores, WebAuthn PRF key wrapping, a WebSocket transport | D-88–D-92 |
| `kontor-anchor` | `no_std` | Publishing signed log heads to C2SP tiled transparency logs, and checking their proofs | D-16, D-54 |

Bindings live under `bindings/` (`python`, `swift`, `kotlin`, `go`, `js`),
each a thin wrapper with its own tests that run the walkthrough.

## 4. Workstreams

Ordered by dependency. Each ends in gated commits on `master`.

| # | Workstream | Delivers | Depends on |
|---|-----------|----------|------------|
| W1 | Types | `DECIMAL`/`NUMERIC`, `REAL`/`DOUBLE PRECISION`, `SMALLINT`, `VARCHAR(n)`/`CHAR(n)`, `DATE`, `TIME`, `TIMESTAMP [WITH TIME ZONE]`, `INTERVAL`, arrays; `CAST` and `::`; exact order-preserving key encodings; decimal and exponent literals | — |
| W2 | Core SQL | The rest of the D-59 core: `WITH` and `WITH RECURSIVE`, window functions, `RIGHT`/`FULL`/`NATURAL` joins and `USING`, `INTERSECT`/`EXCEPT`, the common aggregates and scalar functions, `UNIQUE`/`REFERENCES`/`DEFAULT` constraints, `ON CONFLICT`, `RETURNING`, `ALTER TABLE`, views, the missing `DROP`s; resealing as a background migration (D-81); differential testing against SQLite and PostgreSQL | W1 |
| W3 | JSON | SQL:2023 `JSON` type, `IS JSON`, `JSON_VALUE`, `JSON_QUERY`, `JSON_EXISTS`, constructors, the SQL/JSON path language, `JSON_TABLE`; path-indexed secondary indexes | W1 |
| W4 | Graph | SQL/PGQ: `CREATE PROPERTY GRAPH` over tables, `GRAPH_TABLE (... MATCH ...)` with fixed and bounded variable-length paths; adjacency indexes as key ranges | W2 |
| W5 | Time series | Time-partitioned tables, compressed column pages, `time_bucket` and gap filling, retention by period | W1 |
| W6 | Vectors | `VECTOR(n)` of 32-bit floats, distance functions, `ORDER BY ... <-> ... LIMIT k` nearest-neighbour search, an HNSW index stored as encrypted tree pages | W1 |
| W7 | IR 1.0 | Deterministic CBOR encoding with a CDDL schema (D-84), the text form (D-87), version negotiation (D-85), signed IR (D-86), typed builders; fuzzed decoders | W2–W6 |
| W8 | Offline writes | Serializable keyspaces with tentative offline writes (D-12, D-56, D-170): a local verified replica, a queue that re-validates on reconnect, the 7-day window, and the resolution API; `MODE MERGEABLE` stays refused until M3 (D-40) | — |
| W9 | Delegation | Hourly window keys (D-126, returning the guarantee D-177 deferred), delegation certificates and their revocation in the control log, node checks, delegated queries signed as IR (D-86), a delegate role in `kontor-server`; optional enclave binding through attestation | W7 |
| W10 | Extensions | WASM user-defined functions, index types and triggers through an interpreter that runs on every platform, with author signatures, admin approval, hash pinning, capabilities, fuel and memory limits (D-34, D-35, D-39) | W7 |
| W11 | Anchoring | Optional per-domain publication of log heads to C2SP tiled logs, with inclusion and consistency proofs checked by clients (D-16, D-54) | — |
| W12 | Client API | The `kontor` facade crate: a stable Rust API, the C ABI, and the UniFFI interface | W1–W8 |
| W13 | Bindings | Python, Swift and Kotlin through UniFFI; TypeScript/JS through WASM for browsers, Node and Deno; Go through cgo (D-20, D-61) | W12 |
| W14 | Platforms | Windows; iOS and Android, with device keys in the platform keystore; the browser engine (D-88 to D-92) with a WebSocket transport that browsers can open; Linux ARM64 | W12 |
| W15 | Freeze | Versioned page format, wire protocol and IR with golden files that every later build must read; version negotiation on the wire; reproducible builds, an SBOM and signed releases ([06](06-engineering-and-correctness.md) §6) | W1–W14 |
| W16 | Specifications | TLA+ models of offline submission and of delegation windows and revocation, with trace validation from the simulator (D-37) | W8, W9 |
| W17 | Release | The review package extended to every M2 design, red-team rounds, the docs book for 1.0, `1.0.0-rc.1` | all |

## 5. M2 exit criteria

From [07](07-phasing-and-milestones.md) §4, made concrete:

- Every statement form listed in the 1.0 SQL reference runs on every
  platform, and query results match SQLite or PostgreSQL in differential
  tests over generated schemas, data and queries, wherever the three
  engines define the result.
- Each language's library runs the walkthrough end to end against a real
  node, in CI, on each platform where that language runs.
- Data written by `1.0.0-rc.1` is read by every later build (golden files).
- Browser durability is characterized: what each major browser keeps, for
  how long, and what eviction does to tentative writes (D-88 to D-91).
- The simulation seed targets of D-227 pass with offline clients and
  delegates added.
- The new TLA+ models check, and simulator traces validate against them.
- **A full external security audit** of the cryptography, the protocols
  and the implementation, including the pinned post-quantum library
  (D-101). Until it is done the releases stay candidates (D-251).

## 6. Order of work

W1 to W6 extend the query engine and can land one by one. W8 and W11 do
not depend on them and may be interleaved. W7 comes after the models,
because the IR freezes what they need. W12 to W14 follow the IR, since the
public API exposes it. W15 comes last of the engine work, and the first
release candidate follows it.

## 7. Risks

| Risk | Mitigation |
|------|------------|
| The scope is large and touches every crate | Each workstream lands in gated commits with its own tests; the simulation and the TLA+ trace checks run on every gate |
| New models grow the trusted computing base on clients | Each model is a layer over the same verified rows; nothing new reaches the node except encrypted pages and blinded identifiers |
| Vector and time-series search are fetch-heavy on clients | Delegation (W9) is the planned answer ([05](05-query-and-ir.md) §1); benchmarks record client-side cost first |
| A WASM runtime is large and its JIT cannot run on iOS or in browsers | Use a pure-Rust interpreter, which runs everywhere and supports fuel |
| Browsers cannot open the node's TLS 1.3 with hybrid PQ key exchange directly | A WebSocket transport over HTTPS, with the same signed and encrypted messages inside, so confidentiality and integrity never depend on the browser's TLS |
| Native CI on six platforms is slow and costs minutes | Jobs split per platform, with caching; the simulation and fuzzing stay on Linux |
| Freezing formats too early | Formats freeze at `rc.1`, not before; golden files make every later change explicit |

## 8. Proposals

Design choices made while planning, recorded here for confirmation; they
stand unless revised:

- **P-54.** The WASM extension runtime is `wasmi`, a pure-Rust interpreter:
  `no_std`, fuel metering, and it runs on iOS and inside the browser engine,
  where a JIT cannot.
- **P-55.** JavaScript bindings use `wasm-bindgen`; one package serves
  browsers, Node and Deno.
- **P-56.** Device keys at rest on iOS, Android, macOS and Windows are
  wrapped by the platform keystore (Secure Enclave and Keychain, Android
  Keystore, DPAPI); on Linux they stay as in M1 unless a TPM is configured.
- **P-57.** The browser transport is a WebSocket over HTTPS carrying the
  same `kontor-wire` frames, with the M1 handshake inside it; the outer TLS
  only gets the bytes there.
- **P-58.** Differential testing runs SQLite through its command-line
  program and PostgreSQL in a container in CI, never linked into the
  engine.
- **P-59.** A delegation window is the hour of log time at which the node
  orders the transaction, not of the device clock: the log manifest names
  it, and the node refuses any other (as `RetiredEpoch`), so an entry's key
  never depends on a clock the node does not see. Clients that guess the
  hour wrong build the transaction again, at most three times.
- **P-60.** A delegate's audit trail of the statements it runs (D-86) is
  kept by the delegate, not in the domain's log: queries would otherwise
  cost a control entry each. It is as trustworthy as the delegate.
- **P-61.** An extension is approved by as many admins as re-certification
  needs (the control log's threshold), each with an `Approve` entry naming
  the hash of its module, author key, name and grants; `Withdraw` drops
  every approval. D-35's "admin or threshold of admins" is that threshold.
- **P-62.** Custom index types (D-34) are indexes whose keys an extension
  computes: the structures stay Kontor's ordered and HNSW indexes, so an
  extension never sees or shapes what the node stores.
- **P-63.** What a trigger writes joins the transaction of the write that
  fired it and is signed by that write's author. The transaction does not
  carry the extension's hash, as doc 05 §4 has it; the schema in force at
  that log position names the trigger and its extension. What a trigger
  reads of another keyspace it reads outside the transaction, which is in
  one partition, so those reads are not validated at commit.
- **P-64** (confirmed 2026-12-06). UniFFI is MPL-2.0, a file-level copyleft. Kontor uses it
  unmodified, in `kontor-ffi` only, with a license exception for its own
  crates in `deny.toml`; no other MPL crate is allowed. Distributing the
  bindings carries MPL's one duty for those files: their source stays
  available, which crates.io does.
- **P-65.** The facade opens a device as the `kontor` program keeps it: a
  directory with the device's keys, settings, local log copy and roots.
  Setting a device up (keys, joining, recovery) stays with the program for
  1.0; the facade opens, runs statements and closes. Values cross to other
  languages as six cells (null, boolean, integer, float, text, bytes);
  other types come out as their text and go in as text that SQL casts.

- **P-66.** In a browser, a device's keys at rest are sealed per secret
  with ChaCha20-Poly1305 under a key that HKDF-SHA256 derives from the
  32-byte output of a passkey's WebAuthn PRF extension, evaluated at a
  fixed salt, with the device's name and the secret's name as associated
  data (`kontor-web/`, the device's name prefixed by its length, then the
  secret's name) (D-91). The passkey never reaches Kontor, and a sealed
  secret opens only under that passkey, on that site, for that device,
  under its own name. Without PRF, keys stay in memory for the session
  (D-92); a device whose keys are sealed does not load without it.
- **P-67.** A browser's page store holds appended pages in memory and
  writes them all at a sync: one IndexedDB transaction with strict
  durability that must commit, or OPFS writes and a flush through a
  synchronous access handle in a worker (D-88). Only then does the sync
  attest durability. Pages appended since the last sync are lost with the
  tab, as unsynced pages are with a process; a store reopened after a
  crash reads what was written and the log's recovery scan decides what
  counts, as with files.
- **P-68.** What a witness or a log answers over HTTP allows any origin
  (CORS): it is public and signed, and requests carry no credentials. A
  node takes browsers on a plain WebSocket port meant to sit behind a
  proxy that adds the browser's TLS (`wss://`); inside, the browser and
  the node speak the node's own TLS (P-57), so the proxy sees only
  ciphertext.
- **P-65** is relaxed where there is no `kontor` program to run (phones,
  browsers): `kontor::command` runs the program's commands inside the
  application, with a keystore of the platform's (W14).

## 9. As built

Each workstream adds a section here when it lands, as [15](15-m1-plan.md)
§9 does for M1.

### 9.1 W1: types

- `SMALLINT`, `INT`/`BIGINT` (64-bit), `DECIMAL(p, s)` of up to 38
  digits, `REAL`/`DOUBLE PRECISION` (64-bit floats), `VARCHAR(n)`,
  `CHAR(n)`, `TEXT`, `BYTES`, `UUID`, `DATE`, `TIME`, `TIMESTAMP`,
  `TIMESTAMP WITH TIME ZONE` (stored in UTC), `INTERVAL` (months, days and
  microseconds, as PostgreSQL keeps them) and arrays of any of them.
- `CAST` and `::` follow PostgreSQL's rules for the pairs it allows. A
  stored value that does not fit its column is an error; as in
  PostgreSQL, only a cast to `VARCHAR(n)` or `CHAR(n)` cuts text short.
- Key encodings preserve order for every type, so ranges over keys and
  indexes work for all of them. Decimals compare by value; equal decimals
  of different scales are one key.
- The IR carries each value in one canonical form, the one it prints as.

### 9.2 W2: core SQL

- Queries: `WITH` and `WITH RECURSIVE` (without `SEARCH` and `CYCLE`),
  `INNER`/`LEFT`/`RIGHT`/`FULL`/`CROSS`/`NATURAL` joins and `USING`,
  `UNION`/`INTERSECT`/`EXCEPT` with `ALL`, window functions with frames
  (without `EXCLUDE` and named windows), the common aggregates with
  `FILTER` and `DISTINCT`, and the common scalar functions of text,
  numbers, dates, arrays and bytes. Functions of the clock are left out,
  so a query means the same everywhere.
- Constraints: `DEFAULT`, `UNIQUE` (as unique indexes, which include a
  sealed table's sealed columns, D-117), `REFERENCES` with `NO ACTION`,
  `CASCADE` and `SET NULL`, between unsealed tables of one keyspace so that
  a transaction holds both rows. Clients enforce them, as they enforce
  checks.
- Changes: `INSERT` without a column list and `DEFAULT VALUES`,
  `ON CONFLICT ... DO NOTHING | DO UPDATE`, `RETURNING`.
- Schema: views, which are planned where they are read with the reader's
  policies; `ALTER TABLE` that adds, drops and renames columns without
  rewriting rows (stored rows that end early read the default); renaming
  tables; the missing `DROP`s; `IF [NOT] EXISTS`. A schema statement is
  applied to a copy of the catalog, which keeps it only if every check,
  policy, default and view still plans.
- Resealing (D-81): `SEAL` starts it and freezes the table's rows;
  `kontor reseal` or `kontor tend` writes each row again in its new
  partition, then records the change and retires the old partitions with a
  `Retire` control entry, after which the node orders no write there and
  members destroy the keys. A keyspace's shared partition loses only the
  table's rows. Rows resealed by subject within one partition leave their
  earlier versions in its history under the old subjects' keys.
- Differential tests compare generated queries over generated rows with
  PostgreSQL 17 and SQLite in CI, and against PostgreSQL also `INSERT`,
  `UPDATE` and `DELETE` with `RETURNING`. Where the engines differ by
  design, the SQL reference says so: no negative zero, nulls sort least,
  the C collation, mathematical functions of decimals return floats.

### 9.3 W3: JSON

- The JSON code lives in `kontor-ir` (`json`, `path`) and `kontor-query`
  (`json`), not in a `kontor-json` crate: the IR carries JSON values and
  paths, and the query engine runs them, so a crate between the two would
  depend on both.
- The `JSON` type keeps values as PostgreSQL's `jsonb` keeps them: keys
  sorted shorter first, duplicates dropped, numbers as decimals of up to 38
  digits. `IS JSON`, `JSON()`, `JSON_SCALAR`, `JSON_SERIALIZE`,
  `JSON_OBJECT`, `JSON_ARRAY`, `JSON_ARRAYAGG`, `JSON_OBJECTAGG`, `->` and
  `->>`. JSON is not a key or index key, since equal JSON can be written in
  more than one way.
- `JSON_EXISTS`, `JSON_VALUE` and `JSON_QUERY` with `PASSING`,
  `RETURNING`, wrappers, quotes, `ON EMPTY` and `ON ERROR`, over the
  SQL/JSON path language in lax and strict modes: accessors, filters,
  arithmetic, the item methods of SQL:2023, and the date and time methods
  without templates. Paths are read when the statement is and print as
  PostgreSQL 17 prints them. They run as PostgreSQL's SQL/JSON functions
  run them, with UTC as the time zone.
- `JSON_TABLE` with ordinality, value, query and `EXISTS` columns, `NESTED`
  paths and `ON ERROR`, after the rows it reads in `FROM` (comma, `CROSS`,
  `JOIN ... ON`, `LEFT JOIN ... ON TRUE`), as a step of the query.
- Path-indexed secondary indexes are indexes over expressions: a key is a
  column or an expression of the row's columns that says its type
  (`JSON_VALUE ... RETURNING`, `CAST`, `->>`). Writes compute the values;
  a query that compares the same expression with a value reads the index's
  range. A column an index's expression reads cannot be renamed or dropped.
- Differences from PostgreSQL, in the SQL reference: no `like_regex`, `.**`
  or `.datetime(template)`; dates from 0001 to 9999; `.keyvalue()` ids
  count from 0; `JSON_SERIALIZE` prints as `jsonb`. The differential tests
  generate JSON values, paths, the functions and `JSON_TABLE` against
  PostgreSQL 17, which found PostgreSQL 17.11 reusing the previous row's
  `ON EMPTY` result for a null input to `JSON_QUERY` and `JSON_EXISTS`;
  the tests keep nulls from those functions.

### 9.4 W4: graphs

- `CREATE PROPERTY GRAPH` and `DROP PROPERTY GRAPH` as SQL/PGQ has them:
  vertex and edge tables with keys, labels and properties, and edge ends
  given as columns or found from a foreign key. The catalog keeps each
  graph with everything said and checks it again when its tables change.
- `GRAPH_TABLE ... MATCH ... COLUMNS` with edges in either direction or
  both, label expressions, element and pattern filters, shared names,
  edges quantified up to 16 times, and the four path modes. Unbounded
  quantifiers, path variables, `SHORTEST` and parenthesized path patterns
  are refused.
- The planner lowers a pattern to a union of joins over the graph's
  tables, one for each choice of tables, counts and directions (at most
  4096), so a graph is read with the same policies and verified rows as
  its tables, and adds nothing the node sees. An edge that goes either way
  from a vertex to itself matches once.
- Adjacency indexes are key ranges: an edge table keyed or indexed by its
  source columns is read in the range of a vertex the pattern fixes,
  because narrowing carries a bound across equal columns, and a plan loads
  each range once however many joins read it.
- PostgreSQL 17 has no SQL/PGQ, so the differential tests generate
  patterns over a five-table graph and compare them with the same patterns
  written independently as joins over unions of the tables.

### 9.5 W5: time series

- `date_bin` as PostgreSQL has it and `time_bucket` as TimescaleDB has it
  (origin Monday 2000-01-03; widths in months from 2000-01-01; integers
  with an offset). The differential tests generate both against
  PostgreSQL, `time_bucket` there as functions over `date_bin`.
- Gap filling: `time_bucket_gapfill(width, ts, start, finish)` among the
  `GROUP BY` keys adds the buckets a group lacks, after grouping, and the
  window folds `locf` and `interpolate` fill them as TimescaleDB does
  (integers rounded, halves away from zero; rows outside the range pass
  through). `start` and `finish` are required rather than taken from
  `WHERE`. A differential test compares each generated query with the same
  query written for PostgreSQL with `generate_series` and windows.
- `TIME SERIES (column) EVERY length [KEEP length]` on `CREATE TABLE`. The
  time is the first key column, so rows sort by time and the existing key
  narrowing reads only a range's chunks; no separate partition key was
  needed. With `KEEP`, each chunk is sealed as a data subject of its own,
  and upkeep deletes the rows of chunks wholly older than `KEEP` (by the
  node's time) with their index entries and shreds the chunks: retention
  by data time, beside D-82's retention by write time. Such a table has no
  other subject or retention and cannot be referred to by foreign keys.
- Compressed column pages: upkeep packs the loose rows of closed chunks
  into pages of up to 1024 rows (deltas of deltas, Gorilla XOR, decimal
  deltas, dictionaries, bitmaps; no new dependencies), each sealed as one
  value, after checking that the page reads back to the same bytes. A page
  key sorts among its chunk's rows. Every read of a table's rows goes
  through one page-aware path, and a changed row leaves its page. Tables
  sealed by subject or with write-time retention are not packed, since a
  page has one seal. On mixed test data pages are about 2.5 times smaller
  than the rows; the node still sees each page's size.
- A review of the pages found, and tests then showed, three faults, now
  fixed: clearing a shared partition after a reseal read pages as rows;
  resealing in place by subject left pages sealed for nothing under the
  new rows, so a forgotten subject's paged rows stayed readable (the copy
  now deletes the pages, and upkeep does not pack a table being resealed);
  and packing used rows read before its transaction, so a concurrent write
  could be lost (it now packs what the transaction reads). A `DATE` series
  must have chunks of whole days.

### 9.6 W6: vectors

- `VECTOR(n)`: 1 to 16000 finite 32-bit floats, written and printed as
  pgvector does. The operators `<->`, `<=>`, `<#>` and `<+>` bind as `||`
  does; with them the functions `l2_distance`, `cosine_distance`,
  `inner_product`, `l1_distance`, `vector_dims`, `vector_norm`,
  `l2_normalize`, and element-wise `+ - *`. Distances sum in single
  precision in order and norms in double, as pgvector's source does.
  Vectors are stored in rows but are not keys.
- The differential tests compare generated vector queries with pgvector
  within 32-bit rounding: pgvector's compiler may reorder and fuse its sums,
  so the last bits differ. A relative error of 1e-4 in one distance is
  caught. CI's PostgreSQL runs the pgvector image.
- HNSW indexes with pgvector's operator classes, `m` and
  `ef_construction`. The graph lives in the table's partition as ordinary
  encrypted entries, one per row, holding the vector and its links, not as
  separate tree pages: a node is read where the search needs it, and a
  write changes the nodes it relinks in the same transaction. A row's level
  comes from a hash of its key. A query of one table that orders ascending
  by the index's operator and has a `LIMIT` reads at least 40 candidates
  per partition (four times the limit under a `WHERE`) and sorts them
  exactly; results are approximate, as pgvector's are. Since null sorts
  first in Kontor, this needs a `NOT NULL` column or `NULLS LAST`.
- Graph nodes hold vectors sealed for nothing, so tables sealed by
  subject, kept by write time or in time chunks cannot have an HNSW index,
  and a table with one cannot be resealed. Not built: IVFFlat,
  `hnsw.ef_search`, iterative scans, `halfvec`, `sparsevec`, `bit`, vector
  aggregates.

### 9.7 W11: anchoring

- The tiled log is C2SP tlog-tiles over the RFC 6962 tree the witness
  code already had: `checkpoint`, `tile/<L>/<N>[.p/<W>]` and
  `tile/entries/...`, served by `kontor-server --anchor` over HTTP, with
  `POST /add` for entries (C2SP leaves submission to each log). Entries
  are synced before they are acknowledged; each `--cosigner` witness is
  asked to cosign every checkpoint with the C2SP witness protocol.
- An entry is the domain's signed head, as clients already sign heads for
  witnesses. Clients read tiles themselves and check an RFC 9162
  inclusion proof against a checkpoint signed by the log and cosigned by
  a quorum of named witnesses, and a consistency proof against the newest
  checkpoint kept; `check_anchor` also compares the anchored head with the
  client's own log, so another history shows as a fork.
- Per domain and off by default (D-16): the setting lives with the device
  (`kontor ... --anchor`), not in the control log, and `tend` anchors.
  Entries are at most 2 KiB, so a bundle fits what a client reads.

### 9.8 W8: offline writes

- The local replica is the client's copy of the log (`Kept`), which now
  also keeps, on the device's mirrors, the pages the client read, the
  pages that commits carry in their frames, and the node's greeting. The
  client checks them as it checks the node's. When the node is back, the
  copy first asks it to show that its log continues the copy (rollback
  check), before any request goes through.
- A tentative write is a prepared transaction (author statement signed at
  queue time) stored with its queue time; reconnect assembles it under
  the current epoch with a new submitter statement (D-170). Validation is
  the node's ordinary one: the read set against writes after the read
  version. Only refusals of the write settle it (conflict, unauthorized,
  key custody, retired epoch, limits); an unreachable or untrusted node
  leaves it queued. A duplicate whose transaction is in the log counts as
  committed (an answer lost before the client settled it).
- The window is the client's: 7 days by the device clock (D-56), passed
  in by the application; past it, writes wait for `resolve_tentative`.
- Limits: the statement carries no offline timestamp (doc 04 names one;
  the queue time stays on the device); reads do not see the device's own
  queued writes; kept pages are not evicted; mergeable keyspaces stay
  refused at the SQL level (D-40). The simulator does not yet run offline
  clients in its seeds: W16 adds that with the TLA+ model of offline
  submission.

### 9.9 W7: IR 1.0

- The CBOR encoding, the CDDL schema and the text form were already in
  place from W1–W6; W7 adds the version envelope `[h<"kontor-ir">, version,
  statement]`. Version 1 is the first with guarantees. Reads cover the
  build's version and the two before it (D-85: N-2 backward); forms a
  later version adds are listed by the head name that introduces them,
  which gives negotiation down to a peer's version and an explicit
  `Unsupported` when a statement needs more (N+1 forward). Deprecation
  warnings for versions leaving the window are left to the release that
  first has three versions.
- Signed IR (D-86) signs `author_id || versioned CBOR` under the existing
  IR signature context; its audit hash uses a new label `kontor/v1/ir`.
  W9 puts it on the wire to delegates.
- Typed builders cover the common relational forms; anything else is
  built as the IR enums directly, which are public.
- Schema statements in the catalog partition are now stored versioned,
  so data written from rc.1 carries its IR version.

### 9.10 W9: delegation

- Window keys (D-126) return as `N_e,w = KDF(N_e, "kontor/v1/window" ||
  w)`; doc 14 §2 delegated per epoch (D-177), now per hour. The log
  manifest and the tree's record addresses carry `w`, and it joins each
  entry's associated data, so the format changed before the rc.1 freeze.
  Merged counter values stay under `N_e` (D-188), so they are outside every
  delegation; so are subject rows (D-180).
- The window is the hour of the ordering log time (P-59). The node checks it
  in `admit`, and so does every client that verifies the log.
- A delegation is a control entry: delegate, partition, first and last
  window, whether it may write, the hash of the sealed keys, and optionally
  the hash of an attested measurement (D-5); `EndDelegation` ends one, and
  revoking the delegate ends all of its. Only admins sign them, and only for
  principals with the delegate role. A delegation reaches at most 31 days
  ahead of its entry's log time, and back as far as it likes: keys exist
  only for windows with entries.
- The keys go to the delegate as `share_partition` sends them (KEM, then
  wrapped leaves): the blinding key, `S_e` of every epoch (doc 14 §2
  already lets a delegate see the key set over all history), and `N_e,w`
  for each (epoch, window) in range that has entries, plus the rest of the
  current epoch's windows. A delegation therefore ends at the next epoch
  rotation at the latest (daily, D-44); `end_delegation` rotates at once.
  Re-keys make the delegate's keys stale (they are labelled with the
  re-key count), so it needs a new delegation after one.
- Scope on reads: a row whose entry the delegate cannot open reads as
  absent; in the log tail, a transaction it cannot open masks every row its
  blinded write set names, so no row reads as its older value. It takes
  those write sets on trust until a rebuild records the verdict.
- Writes: the node admits a delegate's transaction only if it is the
  delegate's own, its delegation allows writes, and it covers the window.
  Delegates never rebuild (D-145).
- Signed queries (D-86): `Database::answer` checks that an active member or
  admin signed the statement, runs it with that member as the current user
  and the delegate signing writes, and returns the answer and the audit
  record (P-60). The `kontor` program adds `offer`, `add delegate`,
  `delegate`, `accept`, `serve` and `sql --delegate`.
- Enclave binding is a trait the host implements over its attestation
  checks; the core only requires that the report bind the delegate's KEM
  key and records the measurement's hash.
- Not yet: the TLA+ model of windows and revocation (W16); column-level
  delegation, which needs separately sealed column groups (doc 01 §4).

### 9.11 W10: extensions

- `kontor-ext` runs modules in `wasmi` 2.0 (P-54), `no_std` on every
  target, with its portable loop dispatch (the tail-call dispatch keeps
  its stack only in optimized builds) and NaNs made canonical. Each call
  gets a fresh instance, 100 million units of fuel and 16 MiB of memory by
  default; nothing outlives a call, and there is no clock or randomness.
- The interface: an export over `i64` and `f64` only is called with
  numbers (null in, null out); any other takes `(pointer, length)` of the
  IR's binary form and returns a packed pointer and length, with
  `kontor_alloc` for the arguments. A module may import only `kontor.run`,
  `kontor.take`, and `kontor.fetch` when it was granted a host. A request
  suspends the call (a resumable host trap) until the client answers.
- Storage: `CREATE EXTENSION` puts the module, its author's verifying key,
  the author's signature (context `extension`) and its grants (D-39:
  `read`, `write` and `net`) in the catalog, at most 4 MiB. Approval is in
  the control log (P-61), under the label `kontor/v1/extension`. A client
  binds an extension's functions only if it is approved and the signature
  checks; it caches compiled modules by hash and signature.
- Functions (`CREATE FUNCTION ... LANGUAGE WASM`) are called as
  `keyspace.name(...)` and only compute; they work in filters, policies,
  checks and index keys (P-62). An unapproved one fails when called, and
  so does a write that has to compute it for an index.
- Triggers (`CREATE TRIGGER ... AFTER INSERT|UPDATE|DELETE ON t EXECUTE
  EXTENSION e 'export'`) run after each changed row, in the same
  transaction, and give null to let it stand or text to refuse it. They
  may run statements as the writing principal: reads of their keyspace and
  of those granted, writes where granted (P-63); and reach granted hosts
  through the application's `Fetch`. They nest at most 8 deep. A table
  with an unapproved trigger refuses writes.
- The IR gains `function`, `create-extension`, `create-function`,
  `create-trigger` and their drops, in version 1, which has not been
  released. The `kontor` program gains `extension` and `approve`.
- Not yet: extensions in delegates (D-34 allows them; delegates run
  statements, so functions work there once approved, but triggers' network
  grants need the delegate's host); aggregate and table functions; a
  shared instance across rows for speed; the hash of the extension in the
  transactions its triggers write.

### 9.12 W12: client API

- The `kontor` crate holds the `kontor` program (`cli`) and the facade
  over it (P-65). `Kontor::open(dir)` loads the device, opens its domain
  with the node and the witness as the program does, and goes offline if
  the node cannot be reached; `run(sql, params)` runs a query, a write,
  `BEGIN`, `COMMIT`, `ROLLBACK` or a schema statement; `close` attests
  once more. It runs on the thread that opened it (D-114). `Shared` puts
  it on a thread of its own and takes statements from any thread over a
  channel.
- `kontor-ffi` offers it to other languages. The UniFFI interface (0.33,
  proc macros, no UDL) has an object `Domain` (`open`, `run`, `online`), an
  enum `Cell`, a record `Answer` and an error `KontorError`. The C ABI
  (`include/kontor.h`) follows SQLite's shape: a handle, parameters bound
  one by one, and an answer read cell by cell, every object freed by its
  own call, errors as strings in an out-parameter. A test checks that the
  header declares exactly what the library exports.
- The C ABI is in `UNSAFE.md`; Miri runs its tests each night. Writing
  it showed that `unsafe-check` missed an attribute split across lines;
  it now reads whole attributes.
- Tests: the facade, both interfaces, and the C ABI as a C program calls
  it run against a node in another process: parameters, transactions,
  several threads, offline writes sent on the next open, and errors.
- Not yet: the packages for each language (W13); setting up a device
  through the facade (P-65); prepared statements and streaming answers,
  which the engine would have to offer first.

### 9.13 W13: bindings

- `bindings/` in the code repository holds thin wrappers over
  `kontor-ffi`: Python (`kontor`, native values in and out), Go (cgo over
  the C ABI, linked statically), Kotlin on the JVM (JNA) and Swift (a Swift
  package). Each turns cells into the language's own values, refuses other
  types, and raises the language's own error with the engine's reason.
  UniFFI's code for Python, Kotlin and Swift is generated, not committed,
  by a generator kept outside the workspace at the version `kontor-ffi`
  uses; it is build tooling, never linked, so vet and deny do not cover it.
- Each binding runs one walkthrough (`bindings/WALKTHROUGH.md`): schema,
  parameters of each kind, a committed and a rolled-back transaction, a
  failing check, a join, threads, closing, and a directory with no device,
  against a real node that `with-domain.py` starts. The CI's `bindings`
  job runs all four on Linux on every push. Python and Go were also run on
  the development machine, with sabotaged wrappers to show the tests catch
  them; Kotlin and Swift run only in CI.
- UniFFI's error field is `reason`: Kotlin's exceptions already have a
  `message`.
- Not yet: TypeScript and JavaScript, which need the engine compiled to
  WebAssembly with browser storage and a WebSocket transport (W14); Swift
  on Apple platforms and Kotlin on Android, with W14; packages for each
  language's registry, which wait for the trademark check (D-253).

### 9.14 W14: platforms

- **Windows and Linux ARM64.** The workspace builds and its tests run on
  both in CI on every push; macOS and the iOS simulator run in the macOS
  workflow on every push (D-252).
- **Keystores.** `kontor::Keystore` says where a device keeps its
  secrets: files in its directory by default; `KeychainKeystore` in Swift
  (the iOS and macOS Keychain); `AndroidKeystore` in Kotlin (AES-GCM under
  a key that never leaves the Android Keystore, with the secret's name as
  associated data). `kontor::command`, and `command` in each binding, run
  the program's commands with one (P-65 as relaxed above).
- **The node over a WebSocket.** `kontor-server --websocket <address>`
  takes WebSockets on a node (RFC 6455 framing, masked binary frames only,
  pings answered) and runs the same TLS as on its TCP port over them.
  `kontor-tls` is the client end for the browser: rustls with Kontor's own
  provider (X25519MLKEM768 only; ChaCha20-Poly1305 or AES-128-GCM; Ed25519
  raw public keys; no session resumption, no clock), without a socket of
  its own.
- **The browser.** `kontor-web` builds for `wasm32-unknown-unknown`. The
  device's commands now run on any `kontor::Host`, so the browser's device
  is the program's: pages per P-67, small files in IndexedDB, keys per
  P-66, the node over a WebSocket, witnesses and logs over `fetch`, and
  `persist()` asking for persistent storage and saying whether it was
  granted (D-90). Its JavaScript API is `Device.load(name, prf)`,
  `command`, `open`, `Domain.run` and `close`, with values as JavaScript
  has them. `bindings/web/passkey.js` makes the passkey and gets its PRF
  output. Commands that need files or processes (import from SQLite,
  extensions from files, serving as a delegate) stay with the program.
- Tests: the page store and the sealing of keys on any machine, with
  sabotage of each check caught; in headless Chrome, in a worker, pages
  kept by IndexedDB and by OPFS across reopening, a device's keys found
  under its passkey and not under another, and the TLS handshake with a
  real node over a WebSocket, refused for a stranger and for the wrong
  node; on an Android emulator, the Keystore's sealing and a device set
  up with it; on macOS, the Keychain store. On the iOS simulator a Swift
  package's tests have no keychain (errSecMissingEntitlement, without a
  host app), so that test skips there. The browser, Android and Apple
  tests run only in CI.
- **Browser durability** (exit criterion), from the browsers' own
  documentation: storage is best-effort unless `persist()` is granted
  (Chrome and Safari decide without asking, Firefox asks); best-effort
  storage goes under pressure, least recently used site first; Safari
  with tracking prevention deletes what scripts stored after seven days
  of browser use without interaction, IndexedDB and OPFS included; every
  browser deletes a site's storage whole. So a device is never left half
  there, but can be lost whole, with the writes it queued and no one left
  to report them. The docs book's "What browsers keep" page says this and
  what to do (persist, send queued writes promptly, keep another device or
  recovery codes).
- Not yet: the walkthrough from a browser end to end, and the passkey
  helper against a real authenticator; measuring what each browser keeps
  rather than relying on its documentation; packages for npm, Maven and
  Swift registries (D-253).

### 9.15 W15: compatibility and releases

- **Version negotiation.** The wire's protocol is named by ALPN
  (`kontor/1`, `kontor_caps::net::PROTOCOLS`). A node picks the first of
  its own protocols the client offers, refuses a client that offers none
  of them in the handshake, and one that offers no ALPN at all after it;
  a client refuses a node that agreed to none. The browser's TLS does the
  same. A test with a raw rustls client checks the node's side on its own.
- **Golden files** (`tests/golden/1.0.0-rc.1/` in kontor-server, kontor-kv
  and kontor-sql): a node's, a witness's and a device's directories with
  the answers to thirteen queries over them; every request and answer of
  a recorded client session; and twenty-nine IR statements as text and
  bytes. Every later build must read the directories and give the same
  answers, answer the recorded session byte for byte, and decode the
  statements (or refuse versions outside its window as older). They were
  written before the version became 1.0.0-rc.1, and are written again if a
  format changes before the tag.
- **Releases.** The release workflow builds with paths mapped and
  `SOURCE_DATE_EPOCH` set, and a `reproducible` job builds twice in
  different directories and compares the binaries and libraries. Each
  release carries a CycloneDX SBOM per program, `SHA256SUMS` over
  everything, and a minisign signature of the sums under the project's
  key (the user chose a project key over Sigstore, whose public log would
  name the private repository). The public key is `release/minisign.pub`;
  `release/README.md` says how to verify and how the owner makes the key.
- Not yet: the key itself, which the owner makes offline and adds as the
  `MINISIGN_SECRET_KEY` secret (the workflow refuses to publish without
  it); a reproducible build compared across machines rather than
  directories.

### 9.16 W16: specifications

- `OfflineSubmission.tla`: a device queues writes and sends them later,
  while another client writes; requests arrive late, answers are lost,
  writes are discarded. Nothing is ordered twice or lost, what the device
  reports of each write is true then and later, and what is ordered is
  serializable (36.4 M states). Rejected rules: no duplicate check
  (`Once`), no read-set check (`Serializable`), a duplicate reported
  without looking in the log, and a discard that drops a write already
  sent (both `RefusedTrue`).
- `Delegation.tla`: windows of log time, epochs rotating, writes by
  members and the delegate, and the delegation ended, narrowed or its
  delegate revoked. The delegate writes only in its windows while the
  delegation lasts, reads only what was written in them, and nothing
  written after it ended (371 K states). Rejected rules: windows by the
  writer's clock (`ReadScope`), an end without a new epoch
  (`NoReadAfterEnd`).
- The models found three faults, each confirmed by a test before it was
  fixed. A queued write whose answer was lost was reported aborted when
  sent again: the client looked for it in a log it had not followed.
  Discarding a write that had been sent reported it discarded though the
  node had ordered it, or could still order it from a request held up in
  the network: the client now records that a write was sent before
  sending it, and discards such a write by ordering, under the same
  transaction number, a replacement that deletes a row no one has (a
  transaction has at least one record); the commitment root tells the
  two apart. And only `end_delegation` started a new epoch, so a revoked
  delegate, or one whose delegation was narrowed, read rows written after
  with keys it held; both now rotate, before signing the change.
- Simulation: seeded scenarios of offline clients and of delegates run
  over the message layer, 3,000 seeds per range with the engine's (D-227)
  and fresh seeds nightly, and their traces validate against
  `OfflineSubmissionTrace.tla` and `DelegationTrace.tla`. The first traces
  found a model rule the code had right (a write resent after a lost
  discard is discarded, not aborted). A node mutated to skip the read-set
  check passed the scenario's own checks and failed 10 of 12 traces.
- Not yet: the delegation trace covers one delegation per run, ended or
  revoked; narrowing and re-delegation are tested directly, not traced.
