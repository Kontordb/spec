# 04 — Transactions, Consistency, and Sync

Status: **Draft**.

## 1. Isolation: strict serializable (D-13)

All read-write transactions are strictly serializable; there are no weaker
write isolation levels. Read-only queries may opt
into snapshot reads at a chosen version: a read-only transaction cannot cause
write anomalies, so this costs nothing in correctness.

## 2. Optimistic concurrency over blinded identifiers

Storage nodes must detect conflicts without plaintext.

1. The client engine reads a snapshot at verified version **V**: the latest
   materialized tree plus the committed log tail up to V (§2.1).
2. It executes the transaction locally and produces:
   - **encrypted logical write records** (inserts, updates, deletes of rows),
     not tree pages (D-115);
   - a **blinded read set** and **blinded write set**: keyed hashes, under the
     partition's blinding key, of the rows touched;
   - the read version **V**;
   - its signature (and delegation certificate, if any).
3. The ordering layer (BFT consensus) assigns a commit position. A resolver
   aborts the transaction if anything in its read set was written after V.
   Unrelated rows never conflict, because no tree page is written at commit.
4. Commit order is a single linearizable log, so serializability plus
   real-time order gives strict serializability.

### 2.1 Committed log and deterministic tree rebuild (D-115, D-116)

- The **committed log is authoritative.** Tree pages are a derived,
  verifiable cache of it.
- **Log authentication (D-149).** Each partition's log is hash-chained. Its
  head is included in the domain commit root and in freshness proofs
  (D-124), so a node that withholds a segment breaks the chain visibly.
- **Control log (D-150).** Facts storage nodes must act on (revocations,
  reconfigurations, readiness signals, log time) go in a separate signed,
  hash-chained, **plaintext** control log, which holds no tenant data.
  Encrypted partition logs are never used to tell nodes anything.
- **Tying logs together (D-173).** Every partition-log entry records the
  control-log position and log time at which it was ordered, so "ordered
  before a revocation" (D-155) is well defined across logs and regions. The
  control log carries periodic time entries (heartbeats) so log time keeps
  advancing, and its head is included in freshness proofs (D-124) and in
  witness co-signatures (D-125).
- **Rebuild.** Any member (never a delegate, D-145) holding the partition's write keys may
  fold a span of the committed log into new tree pages. Folding is
  deterministic: the same tree plus the same log span produces bit-identical
  pages and root hash. Tree pages use the synthetic-IV construction keyed by
  the epoch of the rebuild's end position ([14](14-entry-encryption-and-provenance.md) §3, §4), so independent
  rebuilders agree byte for byte.
- **Per-entry provenance (D-142, revised by D-167; see [14](14-entry-encryption-and-provenance.md) §5).** Every leaf entry carries the log
  position of the record that produced it and the hash of its author's
  inner signature (D-120). Readers verify each row they use against the
  signed log record, so rebuilders cannot forge or alter rows. They can only
  omit them, which replay and spot checks detect.
- **Cross-check (D-116).** A new materialized root is accepted only when a
  second, independent rebuilder produces the same root hash and both sign it.
  Until then, readers use the previous tree plus a longer log tail.
- **Fallback.** Readers can always verify by replaying the log from the last
  accepted tree. A wrong rebuild is detectable by any key holder and is
  attributable, because rebuilds are signed.
- **Offline writes** are logical records, so on reconnect they are ordered
  and conflict-checked; no tree rebasing is needed.
- **Re-encryption on reconnect (D-146, revised by D-170; see [14](14-entry-encryption-and-provenance.md) §8).** Epochs rotate daily and nodes
  reject writes under retired epochs (D-126). So on reconnect the client
  re-encrypts and re-signs queued records under the current epoch, keeping
  the original inner signature (D-120) and offline timestamp inside. A
  device removed while offline no longer holds the current epoch key, so
  its offline writes are rejected.
- Log records are stored in fixed-size encrypted pages like everything else
  (D-51), and are covered by the write manifest (D-106).

Notes:

- **Range reads and phantoms.** Range predicates cannot be blinded directly.
  A range scan adds the blinded identifiers of the materialized leaf pages it
  covered to its read set, and every write record carries the blinded
  identifier of the leaf its key falls in. That is coarser (leaf-level)
  conflict detection for ranges, but correct.
- **Leaf lineage across rebuilds (D-156).** A rebuild that splits or merges
  leaves publishes, in its rebuild manifest (D-148), a blinded mapping from
  each old leaf ID to the new leaf IDs covering the same key range. The
  resolver maps a transaction's read-set leaf IDs forward through these
  mappings before checking conflicts, so a write into a leaf that was split
  or merged after the reader's snapshot is still caught. Storage nodes learn
  only that splits and merges happened, which they largely see already from
  page counts. The rule is specified in TLA+ and model-checked before M1
  exits.
- **Both sides mapped (D-175).** The resolver maps **both** read-set and
  write-set leaf IDs forward to the newest cross-checked tree generation
  before comparing, so a writer working from an older tree cannot miss a
  conflict with a reader on a newer one.
- **Uniqueness constraints** use blinded values: the node checks that no
  committed entry has the same HMAC. It learns equality within a partition (or
  across partitions sharing a keyspace-wide blinding key, D-117), not the
  value.
- **Leakage.** Nodes learn how often the same blinded identifier is touched.
  Accepted by default. Oblivious keyspaces use one keyspace-wide conflict
  identifier instead, hiding which rows are written at the cost of
  serialized writes ([03](03-storage-integrity-and-resilience.md) §6).
- **Plaintext constraints** such as `CHECK amount > 0` cannot be verified by
  storage nodes. They are enforced by honest client engines and re-checked
  on read. An authorized but malicious writer can violate them within its
  own write scope.
- **Validator delegates (D-57).** A keyspace may opt in to requiring a quorum
  of validator delegates, holding scoped read keys, to check plaintext
  constraints (CHECK, foreign keys) and co-sign each commit.

## 3. Consensus and ordering

- **Byzantine fault tolerance** across 3f + 1 replicas, with quorums of
  2f + 1. BFT costs more replicas and about one extra round trip compared
  with crash fault tolerance; this is the accepted price of D-4.
- **Pluggable (D-28).** Consensus sits behind a defined interface.
  HotStuff-2 is the first implementation: simple, well analyzed, low latency
  at 4–7 replicas. A DAG-based protocol (for example Mysticeti) can be added
  later without changing the rest of the system.
- **Separate ordering layer (D-29).** Within a home region (D-58), one BFT
  group orders all transactions,
  handling only blinded read/write sets, hashes, and signatures. Storage
  shards hold encrypted pages and replicate them. A single global order makes
  cross-shard transactions strictly serializable without two-phase commit.
  The ordering layer is the throughput ceiling, kept high by handling only
  small metadata and by batching.
- **Signature verification (D-55).** The ordering layer orders transaction
  digests plus blinded read/write sets (a few hundred bytes each). Storage
  shards verify the full hybrid signatures; a transaction that fails
  verification becomes a deterministic no-op at every shard.
  - **Per-replica authentication (D-123).** A client authenticates a
    session with each ordering replica separately (one hybrid signature per
    session), giving a distinct key per replica. Each transaction carries one
    MAC per replica. A transaction is ordered only if 2f + 1 replicas vouch
    for their own MAC and a cached write capability for the blinded
    partition, so no single replica can forge one.
  - **Binding.** The author's content statement covers the blinded read and
    write sets and the read version V; the submitter statement covers the
    content statement and the manifest ([14](14-entry-encryption-and-provenance.md) §5). Both must verify,
    along with the submitter's capability, before conflict entries count
    (D-185). The ordering layer rejects a repeated
    `(partition, author, seq)`.
  - **Invalid transactions do not count.** Conflict resolution for a
    transaction is final only once storage shards attest both statements are
    valid; entries from a transaction that fails verification are discarded
    and cannot abort others.
  - **Lying authorized clients.** A client could still sign a blinded write
    set that does not match its encrypted records. Nodes cannot see this, but
    every key holder can on read or rebuild: the mismatch is provable from the
    signed transaction, flagged, and attributable to the author.
- **Fault budget (D-30).** *f* is configurable with no default; operators
  choose it at deploy time, separately for the ordering layer and for storage
  shards.
- **Small clusters (D-42).** 2–3 node clusters run in a crash-fault-only
  mode (2f + 1; a 2-node cluster tolerates zero faults), clearly labeled as not Byzantine tolerant in tooling and in
  the audit log. Client-side fork and rollback detection stays on.

## 4. Offline writes: per-keyspace consistency (D-12)

Strict serializability cannot hold while a node is disconnected. Each
keyspace declares one of two modes:

| Mode | Offline behavior | Guarantees |
|------|------------------|------------|
| `serializable` | Writes are queued as **tentative**. On reconnect they go through normal validation and may abort. The application is notified. After a configurable window (default 7 days, D-56) they are no longer auto-submitted and are surfaced to the application for explicit resolution. | Strict serializability for everything committed. |
| `mergeable` | Writes use mergeable data types (CRDTs: counters, sets, registers, sequences, maps) and always merge. | Convergence; no cross-row invariants (no uniqueness, no balance checks). |

- **Bounded causal clocks (D-130).** Mergeable writes carry hybrid logical
  clock timestamps that are checked against the signed causal history. A
  timestamp too far ahead of its causal predecessors is rejected, so a
  member cannot win every last-writer-wins merge with a future timestamp,
  and every write remains attributable to its author.
- Mixing modes in one transaction is not allowed; a transaction is in exactly
  one mode.
- Mergeable keyspaces still use signed writes, encryption, and Merkle
  verification. Merges happen in client engines, which hold the keys.

## 5. Sync

- Embedded and edge engines keep a local encrypted replica of the pages they
  need, verified against quorum-signed roots.
- **Timing (D-40).** v1 embedded engines sync to a single node.
  Peer-to-peer sync of mergeable keyspaces ships with the cluster release.
- Sync exchanges pages and transaction logs. It is the same protocol whether
  the peer is a cluster, a single node, or (for mergeable keyspaces) another
  device.

## 6. Geo-distribution (D-58)

- Each domain is **homed** in a region with its own ordering layer, so commits
  within the home region avoid cross-region latency.
- **Cross-region transactions (D-157).** A transaction spanning domains
  homed in different regions is appended to every involved region's
  ordering log. Each region applies it at a position derived
  deterministically from all involved logs (Calvin-style), so every region
  reaches the same commit-or-abort decision without a blocking two-phase
  commit. Cost: one cross-region round trip; the transaction remains
  strictly serializable. The protocol is specified in TLA+ before M4.
- Residency constraints (which regions may store a domain's pages) are part
  of domain policy and inherit through policy floors (D-23).

## 7. Open questions

None outstanding.
