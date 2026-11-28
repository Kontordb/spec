# Decision Log

**Decided** means chosen by the project owner. **Proposed** means
recommended during design discussion and awaiting confirmation.

## Decided

| ID | Decision | Where |
|----|----------|-------|
| D-1 | Threat model covers: compromised host/operator, network attacker, malicious or over-privileged users, supply chain / code bugs, bitrot and storage failure. | [00](00-vision-and-threat-model.md) |
| D-2 | First release natively supports relational, document, graph, and key-value / time-series / vector. | [05](05-query-and-ir.md) |
| D-3 | Deployment order: single node, then distributed cluster, then geo-distributed. Embedded with sync is also supported; its place in the order is open (Q-D.1). | [00](00-vision-and-threat-model.md) |
| D-4 | Resilience means zero data loss, Byzantine fault tolerance, and self-healing. Consistency is favored over availability under partition for serializable data. | [03](03-storage-integrity-and-resilience.md), [04](04-transactions-consistency-and-sync.md) |
| D-5 | Platform agnostic: runs anywhere, with no required special hardware. Enclaves are optional hardening only. | [01](01-architecture-trust-and-keys.md) |
| D-6 | Keys stay with clients by default. Client engines execute queries; storage nodes store, order, and verify encrypted data. | [01](01-architecture-trust-and-keys.md) |
| D-7 | Optional delegation through temporary, scoped sub-keys (what / how / when / who). | [01](01-architecture-trust-and-keys.md) |
| D-8 | Forward secrecy through frequent, automatic epoch rotation. | [01](01-architecture-trust-and-keys.md) |
| D-9 | Tenants include organizations, individual users, SaaS customers, and devices / edge sites. | [02](02-tenancy-and-recovery.md) |
| D-10 | Key recovery is fully configurable per domain: multi-device, threshold, escrow, or none. | [02](02-tenancy-and-recovery.md) |
| D-11 | Full formal verification of the implementation is not the primary assurance strategy. | [06](06-engineering-and-correctness.md) |
| D-12 | Offline writes: each keyspace is either `serializable` (queue and validate) or `mergeable` (CRDTs). | [04](04-transactions-consistency-and-sync.md) |
| D-13 | Strict serializable is the default and only isolation level for read-write transactions; read-only queries may use snapshot reads. (was P-1) | [04](04-transactions-consistency-and-sync.md) |
| D-14 | Verified reads (Merkle proofs, quorum-signed roots) and signed writes are mandatory, with no opt-out. (was P-2) | [03](03-storage-integrity-and-resilience.md) |
| D-15 | The audit log records everything, reads included, always. Entries are encrypted to the domain. (was P-2) | [03](03-storage-integrity-and-resilience.md) |
| D-16 | Anchoring audit-log roots in external transparency logs is optional per domain, off by default. (was P-2) | [03](03-storage-integrity-and-resilience.md) |
| D-17 | History is kept forever by default; retention is configurable for data marked non-critical. (was P-3) | [03](03-storage-integrity-and-resilience.md) |
| D-18 | Crypto-shredding is per data subject by default: a declared subject column gives each subject's rows their own key. (was P-3) | [03](03-storage-integrity-and-resilience.md) |
| D-19 | One secure IR; a SQL:2023 subset (with SQL/PGQ and JSON) is the first front-end; typed builders alongside; GQL and a document API later. (was P-4) | [05](05-query-and-ir.md) |
| D-20 | Client libraries after Rust: Python, TypeScript/JS, Swift, Kotlin, Go — all thin bindings over the one Rust engine. | [05](05-query-and-ir.md) |
| D-21 | A single nested **domain** primitive for all tenant types. (was P-5) | [02](02-tenancy-and-recovery.md) |
| D-22 | A parent domain can read a child only if the child's policy grants it. | [02](02-tenancy-and-recovery.md) |
| D-23 | Parent domains may impose signed, member-visible minimum policies ("floors") on children. | [02](02-tenancy-and-recovery.md) |
| D-24 | MLS (RFC 9420) for group key management within domains. (was P-6) | [01](01-architecture-trust-and-keys.md) |
| D-25 | Recovery defaults per domain kind: person = another device OR printed recovery code; organization = 2-of-3 admins; device/site = re-enrollment by parent; SaaS customer = 2-of-3 customer admins, never the vendor. (was P-7) | [02](02-tenancy-and-recovery.md) |
| D-26 | A domain cannot hold data until a verified recovery path exists, unless the owner explicitly chooses "None". | [02](02-tenancy-and-recovery.md) |
| D-27 | Periodic liveness checks of recovery shares, with warnings when a policy is at risk. | [02](02-tenancy-and-recovery.md) |
| D-28 | Consensus is pluggable behind an interface; HotStuff-2 is the first implementation. (was P-8) | [04](04-transactions-consistency-and-sync.md) |
| D-29 | A separate BFT ordering layer orders all transactions (blinded sets and hashes only); storage shards hold pages. | [04](04-transactions-consistency-and-sync.md) |
| D-30 | Fault budget *f* is configurable with no default; operators choose at deploy time. | [04](04-transactions-consistency-and-sync.md) |
| D-31 | Key encapsulation is post-quantum only: ML-KEM, no classical component. (was P-9) | [01](01-architecture-trust-and-keys.md) |
| D-32 | Every transaction carries a hybrid Ed25519 + ML-DSA signature. | [01](01-architecture-trust-and-keys.md) |
| D-33 | Crypto agility through a small set of named, versioned cipher suites; deprecated suites are readable but not writable. | [01](01-architecture-trust-and-keys.md) |
| D-34 | Extensions are WASM modules running in the client engine or a delegate. (was P-10) | [05](05-query-and-ir.md) |
| D-35 | Extensions must be author-signed, approved by a domain admin (or threshold of admins), pinned by hash, with their capabilities listed; approvals are audited. | [05](05-query-and-ir.md) |
| D-36 | Rust with deterministic simulation testing as the correctness backbone. (was P-11) | [06](06-engineering-and-correctness.md) |
| D-37 | Protocol specifications in TLA+, with trace validation against the implementation. | [06](06-engineering-and-correctness.md) |
| D-38 | A custom minimal async executor, deterministic by construction. | [06](06-engineering-and-correctness.md) |

## Proposed

| ID | Proposal | Where |
|----|----------|-------|
| P-12 | Extension capabilities: pure compute by default; reading other keyspaces, writing (triggers), and network access (per host) each require an explicit grant. | [05](05-query-and-ir.md) |

## Cross-cutting open questions

- Q-D.1: Where does embedded-with-sync sit in the delivery order? Because the
  client engine is the query engine in the D-6 model, an embedded engine
  exists from the first release; the open part is when *peer sync* ships.
- Q-D.2: Licensing and governance model.
- Q-D.3: Clusters of 2–3 nodes cannot be Byzantine tolerant. Refuse them, or
  allow a clearly labeled crash-fault-only mode?
