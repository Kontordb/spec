# 04 — Transactions, Consistency, and Sync

Status: **Draft**.

## 1. Isolation: strict serializable (D-13)

All read-write transactions are strictly serializable; there are no weaker
write isolation levels. Read-only queries may opt
into snapshot reads at a chosen version: a read-only transaction cannot cause
write anomalies, so this costs nothing in correctness.

## 2. Optimistic concurrency over blinded identifiers

Storage nodes must detect conflicts without plaintext.

1. The client engine reads a snapshot at verified version **V**.
2. It executes the transaction locally and produces:
   - encrypted page writes;
   - a **blinded read set** and **blinded write set**: HMACs, under the
     keyspace blinding key, of the keys or pages touched;
   - the read version **V**;
   - its signature (and delegation certificate, if any).
3. The ordering layer (BFT consensus) assigns a commit position. A resolver
   aborts the transaction if anything in its read set was written after V.
4. Commit order is a single linearizable log, so serializability plus
   real-time order gives strict serializability.

Notes:

- **Range reads and phantoms.** Range predicates cannot be blinded directly.
  Range scans add the *index pages* they traversed to the read set. That is
  coarser (page-level) conflict detection, but correct, because those pages
  cover the scanned range.
- **Uniqueness constraints** use blinded values: the node checks that no
  committed entry has the same HMAC. It learns equality within a keyspace,
  not the value.
- **Leakage.** Nodes learn how often the same blinded identifier is touched.
  Accepted by default; ORAM keyspaces avoid it
  ([03](03-storage-integrity-and-resilience.md) §6).
- **Plaintext constraints** such as `CHECK amount > 0` cannot be verified by
  storage nodes. They are enforced by honest client engines and re-checked
  on read. An authorized but malicious writer can violate them within its
  own write scope. See Q-4.3.

## 3. Consensus (P-8)

- Byzantine fault tolerant replication across 3f + 1 replicas, with quorums
  of 2f + 1.
- Candidate protocol families: HotStuff-2 (simple, linear communication) and
  DAG-based protocols such as Narwhal/Bullshark or Mysticeti (high
  throughput). Selection is open (Q-4.1).
- BFT costs more replicas and about one extra round trip compared with crash
  fault tolerance. This is the accepted price of D-4.

## 4. Offline writes: per-keyspace consistency (D-12)

Strict serializability cannot hold while a node is disconnected. Each
keyspace declares one of two modes:

| Mode | Offline behavior | Guarantees |
|------|------------------|------------|
| `serializable` | Writes are queued as **tentative**. On reconnect they go through normal validation and may abort. The application is notified. | Strict serializability for everything committed. |
| `mergeable` | Writes use mergeable data types (CRDTs: counters, sets, registers, sequences, maps) and always merge. | Convergence; no cross-row invariants (no uniqueness, no balance checks). |

- Mixing modes in one transaction is not allowed; a transaction is in exactly
  one mode.
- Mergeable keyspaces still use signed writes, encryption, and Merkle
  verification. Merges happen in client engines, which hold the keys.

## 5. Sync

- Embedded and edge engines keep a local encrypted replica of the pages they
  need, verified against quorum-signed roots.
- Sync exchanges pages and transaction logs. It is the same protocol whether
  the peer is a cluster, a single node, or (for mergeable keyspaces) another
  device.

## 6. Open questions

- Q-4.1: Consensus protocol selection, and whether the ordering layer and
  storage layer are separated (as in FoundationDB) or combined.
- Q-4.2: How long tentative offline writes may wait before the application
  must resolve them.
- Q-4.3: Whether to offer "validator" delegates that re-check plaintext
  constraints on commit for keyspaces that need them.
- Q-4.4: Geo-distributed mode: commit latency budget and data residency
  controls (placement constraints per domain).
