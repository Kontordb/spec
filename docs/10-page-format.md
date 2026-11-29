# 10 — Page Format

Status: **Draft**. Structure decided (D-102 to D-108, revised by D-115). Implements D-14,
D-17, D-51, and cipher suites from [09](09-cipher-suites.md).

## 1. Page size (D-102)

Every page in a keyspace has the same fixed size (D-51). The default is
**16 KiB**, configurable per keyspace from 4 KiB to 64 KiB at keyspace
creation. Tree pages are addressed by `(page_no, version)` and log pages by
`(author_id, seq, page_index)` (D-178); all pages are immutable once written.

## 2. Layout

```
┌───────────────────────────── 16 KiB ─────────────────────────────┐
│ Header (plaintext, 140 B) │ Encrypted body          │ AEAD tag    │
│                          │ (page_size - 156 B)     │ (16 B)      │
└──────────────────────────────────────────────────────────────────┘
```

### 2.1 Header: minimal plaintext (D-104)

> **Superseded.** The current header is [14](14-entry-encryption-and-provenance.md) §9 (D-171, 140 bytes; log pages unwrapped). The table below is the earlier version.

Only what a storage node needs to route, verify, and a client needs to
decrypt. The whole header is AEAD associated data, so it cannot be altered.

| Field | Size | Notes |
|-------|------|-------|
| `magic` | 4 | `KNTR` |
| `format_version` | 2 | Page format version |
| `suite_id` | 2 | D-93 |
| `domain_id` | 16 | Stable opaque ID (D-47) |
| `keyspace_id` | 16 | Opaque, random |
| `partition_id` | 16 | Blinded sealed-partition ID; nodes enforce per-partition write rights (D-117, D-148) |
| `page_no` | 8 | |
| `version` | 8 | For log pages, the author's client sequence number; for rebuilt pages, the log position the rebuild ends at (D-148) |
| `epoch` | 8 | Epoch key used (D-44) |
| `window` | 8 | Window index of the page wrapper key (D-126) |
| `salt` | 32 | Random for fresh writes, log-derived for rebuilds ([09](09-cipher-suites.md) §5, D-147) |
| **Total** | **120** | |

All integers are big-endian. Page type, tree level, and entry counts are
inside the encrypted body, so storage nodes do not learn tree shape from
headers.

### 2.2 Encrypted body

```
page_type   u8      leaf | internal | chunk | overflow-index | ...
level       u8      0 = leaf
entry_count u16
entries     ...     type-specific
padding     zeros   to the fixed size (D-51)
```

Large values are split into fixed-size **chunk pages**, referenced from leaf
entries.

## 3. Merkle-ized B-tree (D-103)

Every child reference carries the child's hash:

```
child_ref = page_no (8) || version (8) || hash (32 or 48, by suite)
hash      = suite_hash("kontor/v1/page-hash" || header || ciphertext || tag)
```

- The hash covers **ciphertext**, so it can be checked without keys.
- Walking the index from a verified root already fetches every page on the
  path, so verifying a read costs one hash per fetched page and no extra
  fetches.
- **Roots.** Each accepted rebuild produces one root per partition tree
  (D-115, D-117). Partition roots and the committed-log head are combined
  into a **domain commit root**, which is the
  value signed by the quorum (D-14) or, in single-node mode, by the node and
  gossiped between clients (03 §2.2).

### 3.1 Write manifests (node-visible integrity, D-106, D-148)

> **Revised.** Manifest keys per page kind and submitter-signed log
> manifests: see [14](14-entry-encryption-and-provenance.md) §9 (D-178).

Child hashes live inside encrypted parent pages, so storage nodes cannot read
them. For self-healing without keys (03 §4), nodes scrub against signed
plaintext manifests of `(keyspace_id, partition_id, page_no, version, hash)`:

- **Log manifest.** Signed by the transaction's author, covering its log
  pages. Pages are identified by the author's own sequence number, not by a
  commit version, since the commit position is assigned only after ordering.
- **Rebuild manifest.** Signed by the cross-checked rebuilder pair (D-116),
  covering the tree pages a rebuild produces.

Manifests reveal nothing nodes do not already see: which pages were written,
in which partition, and when.

## 4. Writing new versions (D-105, revised by D-115)

- Transactions commit **logical write records** to the committed log, not
  tree pages ([04](04-transactions-consistency-and-sync.md) §2.1).
- A **rebuild** folds a span of the log into new versions of the changed
  pages **and their path to the root** (path copying). Old versions stay in
  place. One rebuild produces one new root per partition tree.
- Because history is kept forever (D-17), old versions are reclaimed only
  under retention policy (D-82) or after crypto-shredding (D-53).
- Space amplification from path copying is accepted; high fan-out (16 KiB
  pages) keeps paths short, and batching many log records per rebuild
  amortizes it.

## 5. Verification order (Defended Rust typestate, D-72)

> **Superseded.** The current typestate chain is in [14](14-entry-encryption-and-provenance.md) §9.

```
RawPage            -- bytes from a storage node
  → Page<Hashed>       hash computed
  → Page<Verified>     hash matches the parent's child_ref (or a signed root)
  → Page<Decrypted>    AEAD opened with the derived page key
```

Only `Page<Verified>` can be decrypted, and only `Page<Decrypted>` exposes
entries, so unverified data cannot reach query execution.

## 6. Storage-node disk layout (D-107)

Storage nodes store pages **log-structured**: immutable pages are appended to
segment files, with an index from `(keyspace_id, page_no, version)` to
segment offset. This gives sequential writes, matches immutable versions,
and makes scrubbing a sequential scan against the write manifest. Segments
are checksummed and erasure-coded across nodes (D-52).

## 7. Open questions

- Q-10.1: Leaf entry encoding (key prefix compression, value inlining
  threshold). Decided during M0 from simulation and benchmark data
  (D-108); the `format_version` header field allows later changes.
