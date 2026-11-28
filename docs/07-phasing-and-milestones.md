# 07 — Phasing and Milestones

Status: **Draft**. Milestone structure decided (D-63 to D-65).

## 1. Principles

1. **The security foundation is never phased.** Encryption, signed writes,
   verified reads, the audit log, versioned cipher suites, and deterministic
   simulation are present from the first line of code. Every milestone ships
   the full security model for whatever it contains.
2. **Each milestone is usable by itself.** Each one is something a developer
   could build on, not a slice of a half-built system.
3. **Follow the rollout order (D-3):** single node, then cluster, then geo.
4. **Protocols ship only with their TLA+ spec and trace validation (D-37).**

## 2. What "1.0" means (D-63)

**1.0 is M2**: a complete, secure, multi-model, single-node database on every
first-release platform with every client binding. The "first release"
commitments in D-59 (SQL subset), D-61 (bindings ship together), and D-62
(platforms) apply to 1.0. Clustering (M3) and geo-distribution (M4) follow as
later releases.

## 3. Previews (D-64)

M1 onward are published as **developer previews**: clearly labeled, with no
compatibility guarantees for on-disk format, wire protocol, or IR. Format
and IR compatibility guarantees begin at 1.0. Previews exist to get early
feedback and, above all, early external security review.

## 4. Milestones (D-65)

### M0 — Foundations (internal)

| Area | Contents |
|------|----------|
| Correctness | Deterministic simulation framework; custom executor (D-38); fault injection for disk, clock, network |
| Code discipline | `kontor-caps` capability traits; `no_std` core crate layout; lint baseline, `UNSAFE.md` check, and `cargo-vet` criteria in CI (D-66 to D-73) |
| Cryptography | Versioned cipher suites (D-33): ML-KEM (D-31), hybrid Ed25519 + ML-DSA (D-32), both AEADs (D-45); constant-time review (D-43) |
| Storage | Fixed-size encrypted page format (D-51); Merkle authentication (D-14); local checksumming and scrubbing |
| Specs | TLA+ for single-node commit and page versioning |
| Platform | Rust on Linux |

**Exit:** single-process encrypted, verified KV store passes continuous
simulation with disk-fault injection; CI enforces the code-discipline rules
in [08](08-rust-code-discipline.md); page format and suite identifiers
reviewed.

### M1 — Secure single node (preview)

| Area | Contents |
|------|----------|
| Architecture | Client engine plus one untrusted storage node (D-6) |
| Tenancy and keys | Domains with nesting and floors (D-21 to D-23, D-48); MLS (D-24); epoch rotation (D-44); `SEALED BY` partitioning (D-46) |
| Recovery | Defaults per domain kind, no-data-without-recovery, liveness checks, proactive re-sharing (D-25 to D-27, D-50) |
| Integrity | Signed writes, verified reads, audit log including reads (D-14, D-15); client fork and rollback detection (03 §2.1) |
| History | Keep-forever history (D-17); per-subject crypto-shredding with key-deletion tree (D-18, D-53) |
| Transactions | Strict serializable (D-13) with blinded conflict detection |
| Query | Public IR, draft (D-60); key-value and core relational SQL (D-59, partial) |
| Platform | Rust on Linux and macOS |

**Exit:** Byzantine-storage-node scenarios (forging, withholding, replaying,
forking) all detected in simulation; first external security review of the
key hierarchy, recovery, and shredding designs.

### M2 — Multi-model and reach = 1.0

| Area | Contents |
|------|----------|
| Models | Document/JSON, graph (SQL/PGQ), time-series and vector extensions; full D-59 subset |
| Clients | Python, TypeScript/JS, Swift, Kotlin, Go together (D-61) |
| Platforms | Linux, macOS, Windows, iOS, Android, WASM browser (D-62) |
| Offline | Serializable keyspaces with tentative offline writes syncing to a single node (D-12, D-56) |
| Delegation | Scoped, epoch-bounded delegation keys (D-7, D-8); optional enclave binding |
| Extensions | WASM extensions with approval and capabilities (D-34, D-35, D-39) |
| Audit | Optional external anchoring via C2SP logs (D-16, D-54) |
| Stability | On-disk format, wire protocol, and IR frozen with compatibility guarantees |

**Exit:** full external security audit (cryptography, protocols, and
implementation); differential SQL testing against reference engines;
browser durability characterized (Q-6.4).

### M3 — Cluster

| Area | Contents |
|------|----------|
| Consensus | Pluggable interface; HotStuff-2 (D-28); separate ordering layer (D-29, D-55) |
| Storage | Sharded storage nodes; erasure coding derived from *f* (D-52); cross-node self-healing |
| Topologies | Operator-chosen *f* (D-30); crash-only 2–3 node mode (D-42) |
| Sync | Peer-to-peer sync and mergeable (CRDT) keyspaces (D-12, D-40) |
| Constraints | Validator delegates (D-57) |

**Exit:** simulation with up to *f* Byzantine nodes in both the ordering
layer and storage shards; trace validation of HotStuff-2 against its TLA+
spec; external review of consensus integration.

### M4 — Geo

| Area | Contents |
|------|----------|
| Placement | Domain homing and residency constraints (D-58) |
| Commits | Cross-home-region protocol (Q-4.5) |
| Privacy | ORAM keyspaces (03 §6) |

**Exit:** region-loss and partition scenarios in simulation; latency budget
met for home-region commits.

## 5. Open questions by milestone

| Question | Must be resolved by |
|----------|---------------------|
| Q-8.1 Custom statics lint, Q-8.2 test-code rules | M0 |
| Q-5.2 Schema syntax | M1 |
| Q-5.3 IR wire format and compatibility window | Draft in M1, frozen in M2 |
| Q-6.4 Browser storage backend | M2 |
| Q-4.5 Cross-home-region commits | M4 |
