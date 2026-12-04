# 03 — Storage, Integrity, and Resilience

Status: **Draft**.

## 1. Storage substrate

- All data models are layered on one **ordered key-value substrate** of
  encrypted, versioned pages (see [05](05-query-and-ir.md) §1).
- Pages are immutable once written. New versions are new pages
  (copy-on-write). This gives time travel almost for free (D-17).
- **Fixed-size pages (D-51).** Each keyspace has one fixed page size; large
  values are split into fixed-size chunks. Storage nodes see page counts, not
  record sizes.
- Indexes (B-tree, inverted, graph adjacency, time-series, vector) are made
  of encrypted pages too. The client engine walks them by fetching pages.

## 2. Verified reads and signed writes (D-14)

Since storage nodes are untrusted, these are mandatory, with no opt-out:

- **Merkle-authenticated storage.** Pages form a Merkle tree per sealed partition (D-117).
  Every read returns the page plus a proof up to a version root.
- **Quorum-signed roots.** In clustered modes, each committed version root
  carries a quorum certificate from 2f + 1 replicas. Clients reject roots
  without one. This defeats stale-root, rollback, and fork attacks by up to
  *f* Byzantine nodes.
- **Signed writes.** Every transaction is signed by its author (or a delegate
  plus delegation certificate). Storage shards verify signatures after
  ordering (D-55, D-123); clients verify on read.
- **Tamper-evident audit log (D-15).** An append-only, hash-chained log of
  **everything**: commits, reads, grants, membership and policy changes.
  Entries are encrypted to the domain, so storage nodes cannot read them.
  - Reads are logged as **page fetches from storage nodes**. Nodes append
    signed **fetch receipts** (D-127) keyed by the reader's one-time pass
    (D-229), so a client cannot skip them. Only the domain can map pseudonyms to principals. A client re-reading data it
    already holds (cache, offline replica, peer sync) leaves no trace; that is
    an inherent limit of client-side execution.
  - In oblivious keyspaces, read entries record the keyspace, not the page.
- **External anchoring (D-16, D-54).** Optional per domain, off by default:
  the domain periodically publishes its signed log root to a C2SP tiled
  transparency log with witness co-signing. Domains may use public witnesses
  or run their own.

### 2.0 Quorum certificate size

Post-quantum signatures cannot be aggregated, so a quorum certificate is
2f + 1 hybrid signatures (about 10 KB at f = 1 and 17 KB at f = 2). Clients
verify each root's certificate once and cache the result; per-page proofs
then chain to the cached root, so the cost is per root, not per read.

### 2.1 Freshness (D-124)

A quorum certificate proves a root was committed, not that it is the latest.
A strictly serializable read therefore includes a client-chosen nonce, and
2f + 1 replicas sign "the latest root as of this nonce". Snapshot reads
(D-13) may skip this and are labeled as possibly stale.
- **Consensus batches (D-176, revises D-154).** Nonces are batched and the
  batch is ordered through consensus: one quorum certificate over one agreed
  latest root (and control-log head, D-173) per batch. Every reader in the
  batch verifies that one certificate, cached, so the per-read cost is an
  inclusion proof plus up to one batch interval (default 10 ms) of latency.

### 2.2 Single-node and crash-only modes

A single untrusted node can fork or roll back history. Mitigations:

- **Witnesses on by default (D-125).** Roots are co-signed by lightweight
  witnesses using the C2SP witness protocol (D-54). A node cannot show
  different roots to different clients without the witnesses noticing.
  Witnesses also provide the freshness signature (D-124) in these modes.
- **Checkpoints at enrollment and recovery (D-125).** Enrolling a device or
  recovering a domain hands over the last root the domain saw, so new,
  recovered, and browser-session clients start with memory.

- Each client remembers the highest version it has seen and rejects
  regressions (monotonic reads per client).
- Clients gossip signed version roots with each other, directly or via a
  second untrusted channel. Any fork is then detected as two different
  signed roots for the same version (fork-linearizability, in the style of
  SUNDR).
- Confidentiality is unaffected.

## 3. Zero data loss (D-4)

- A commit is acknowledged only after it is durable (`fsync`, verified) on a
  write quorum of 2f + 1 replicas.
- Single-node mode: durability is bounded by one machine. Kontor supports
  local redundancy (multiple disks or devices) and continuous encrypted
  backup to any untrusted target, and documents the weaker guarantee.
- The storage layer must handle `fsync` failure correctly (no retry after a
  failed `fsync` without re-verifying) and must not trust disks to persist
  writes in order.

## 4. Self-healing (D-4)

- **Checksums and hashes on everything.** Hashes cover ciphertext, so
  storage nodes verify integrity **without keys**.
- **Background scrubbing** on every node compares pages against the write
  manifest (D-106), since nodes cannot read the Merkle structure inside
  encrypted pages.
- **Repair** from replicas or from erasure-coded parity (Reed–Solomon across
  nodes or failure domains). Code parameters are derived from *f* so data
  survives f Byzantine plus f crashed or corrupted nodes (D-52);
  operators may override. Repair is automatic; operators are notified,
  not required.
- **Byzantine repair data** is checked against hashes before use, so a lying
  node cannot "repair" good data into bad.

## 5. Time travel and deletion

- **History is kept forever by default (D-17).** Retention can be shortened
  per keyspace for data the domain marks as non-critical.
- **Deletion is crypto-shredding.** Data is made unrecoverable by destroying
  the epoch or row-class keys protecting it. Physical page reclamation
  follows asynchronously. This is how GDPR-style erasure works despite
  immutable history.
- **Per data subject by default (D-18).** A schema declares a subject column
  (for example a user ID). Each subject's rows are encrypted under a
  subject key, so erasing one person is a single key destruction, effective
  across all history and backups. This is what reconciles "keep forever"
  with the right to erasure.
- **Key-deletion tree (D-53).** A wrapped subject key stored in immutable
  history or a backup would survive "deletion" as long as its wrapping key
  exists. So subject keys are leaves of a tree in which each node encrypts
  its children. Shredding a subject replaces the keys on its path to the
  root and destroys the old root: O(log n) re-wrapping per deletion. Old
  copies of the tree in history and backups become undecryptable.
- **Custody of the deletion root (D-118).** Shredding is only real once
  *every* key able to reach the old root is gone. So:
  - The deletion root is never wrapped under a persistent key (domain root,
    keyspace key, or retained epoch key). It lives only in member devices'
    memory and secure local storage, and in the recovery mechanism.
  - Because a long-lived recovery secret that could unwrap an old root would
    let archived ciphertext undo a deletion, **recovery is rotated** as part
    of each deletion epoch (new recovery shares, D-228, or device re-wrap).
  - **Static recovery codes (D-152).** A printed code cannot rotate. The
    recovery slot it protects is rewritten every deletion epoch and old
    copies are tombstoned (D-121), and a deletion completes once all online
    devices have rotated. Residual risk, documented: someone holding the
    printed code *and* an old recovery slot secretly archived by a storage
    node could recover a pre-deletion root.
  - **Deletion epochs.** Deletions are batched (default daily). Each epoch
    creates a new deletion root. A deletion is immediately unreadable to
    honest clients and shown as **pending** until an admin's device has dropped
    the old root and recovery has rotated; then it is **complete** (D-242).
    Other devices drop it when they follow the log.
    Both transitions are in the audit log, and status is visible to the
    domain.
  - **Devices compromised before a deletion** may still hold the old root.
    This is the same limit as revocation: anything held before deletion
    cannot be clawed back (D-119; see [00](00-vision-and-threat-model.md)
    §3.2).

### 5.0 What per-subject erasure covers (D-122)

| Structure | Treatment |
|-----------|-----------|
| Subject's rows and chunks | Under the subject key |
| Committed-log record payloads and their inner commitments (D-151) | Under the subject key; only the record's existence and envelope remain |
| Secondary-index entries for those rows | Under the subject key |
| B-tree separators | Contain key values (needed for ordered scans); subject-derived separators clear at the next full rebuild, or by deep erasure ([14](14-entry-encryption-and-provenance.md) §10) |
| Audit entries about the subject | Name the subject by a pseudonym encrypted under the subject key |
| Uniqueness and blinded hashes | Tombstoned (D-121) at deletion |

**Documented residue:** old blinded hashes may survive in archived copies.
They are keyed hashes, so only a holder of the partition's blinding key can
test a guessed value against them; they reveal nothing to storage nodes.

## 5.1 Rewriting history verifiably (D-120, D-121)

Compaction re-encryption (01 §5), resealing (D-81), and suite migration
(D-98) rewrite old pages, which would otherwise break historical hashes,
signed roots, manifests, and anchors.

- **Two signatures per write (D-120).** *Revised: authors sign one
  ciphertext-independent content statement and submitters sign the manifest
  ([14](14-entry-encryption-and-provenance.md) §5, D-167).* Every transaction's author signs
  both the ciphertext-level record (verifiable by storage nodes) and an
  **inner plaintext commitment** (a hash of the logical write records), which
  is stored inside the encryption. The inner signature survives
  re-encryption, so authorship of historical data remains provable to key
  holders after any rewrite.
- **Re-certification.** A rewrite produces a signed **re-certification
  record** mapping each old root to its new root, signed by a threshold of domain admins (D-143, default 2-of-3) and cross-checked by a second
  independent rebuilder like any rebuild (D-116). Chaining through these
  records keeps old quorum-signed roots and external anchors valid.
- **Signed tombstones (D-121).** Reclaiming a page (retention, shredding, or
  replacement by a rewrite) writes an authenticated tombstone stating who
  reclaimed it and why. Scrubbing and repair (§4) honour tombstones and
  never restore those pages. "Immutable" (§1) means pages are never modified
  in place; they can be superseded and reclaimed only through this process.

## 6. Access-pattern leakage

Storage nodes see which pages are fetched and when.

- Default: accepted and documented leakage.
> **Deferred to M4 (D-172).** Oblivious reads are not part of M1–M3; the
> design below is a candidate to be redone and reviewed in isolation.

- **Opt-in per keyspace: oblivious reads** (`ACCESS OBLIVIOUS`, D-80) for
  sensitive keyspaces.
- **Mechanism: single-server PIR (D-158).** Clients fetch pages by private
  information retrieval (a lattice-based scheme from the YPIR/Spiral family)
  from any one storage node, over the immutable versioned pages. Each fetched
  page is still verified against its parent's hash up to a signed root
  (D-103). No mutable physical ORAM layer is needed, so versions, manifests,
  and roots are unchanged. Cost: the node scans the whole keyspace for every
  page read (on the order of 5 GB/s per core at survey time).
- **Fixed-shape reads (D-158).** Every query in an oblivious keyspace fetches
  a fixed, padded number of pages, so tree depth and query shape do not leak.
  A page that fails verification is handled silently (the node is marked
  Byzantine and the read goes elsewhere) with no visible abort or retry
  pattern, which would otherwise reveal which page was read.
- **Size limit (D-159).** Tooling warns when an oblivious keyspace exceeds a
  configurable size (default 10 GB) and shows the expected per-read server
  cost. There is no hard limit.
- **Claim.** Against up to *f* Byzantine nodes, a read in an oblivious
  keyspace reveals nothing about which page was read beyond its keyspace,
  its (padded) count, and its timing. Writes, commit timing, and keyspace
  size remain visible. Writes use a single keyspace-wide conflict identifier
  (D-129), so they are effectively serialized.
- **Research track (D-158).** MVP-ORAM (NDSS'26), a multi-version Path ORAM
  over Byzantine-replicated servers, is evaluated before M4 for keyspaces
  too large for PIR. Its conditions (honest, mutually trusting clients;
  per-access consensus; synchrony for its strong variant) must be resolved
  before it can be adopted.

## 7. Open questions

None outstanding.
