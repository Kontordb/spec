# Decision Log

**Decided** means chosen by the project owner. **Proposed** means
recommended during design discussion and awaiting confirmation.

## Decided

| ID | Decision | Where |
|----|----------|-------|
| D-1 | Threat model covers: compromised host/operator, network attacker, malicious or over-privileged users, supply chain / code bugs, bitrot and storage failure. | [00](00-vision-and-threat-model.md) |
| D-2 | First release natively supports relational, document, graph, and key-value / time-series / vector. | [05](05-query-and-ir.md) |
| D-3 | Deployment order: single node, then distributed cluster, then geo-distributed. Embedded engines exist from v1 and sync to a single node; peer sync ships with the cluster release (D-40). | [00](00-vision-and-threat-model.md) |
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
| D-29 | A separate BFT ordering layer (one per home region, see D-58) orders all transactions (blinded sets and hashes only); storage shards hold pages. | [04](04-transactions-consistency-and-sync.md) |
| D-30 | Fault budget *f* is configurable with no default; operators choose at deploy time. | [04](04-transactions-consistency-and-sync.md) |
| D-31 | Key encapsulation is post-quantum only: ML-KEM, no classical component. (was P-9) | [01](01-architecture-trust-and-keys.md) |
| D-32 | Every transaction carries a hybrid Ed25519 + ML-DSA signature. | [01](01-architecture-trust-and-keys.md) |
| D-33 | Crypto agility through a small set of named, versioned cipher suites; deprecated suites are readable but not writable. | [01](01-architecture-trust-and-keys.md) |
| D-34 | Extensions are WASM modules running in the client engine or a delegate. (was P-10) | [05](05-query-and-ir.md) |
| D-35 | Extensions must be author-signed, approved by a domain admin (or threshold of admins), pinned by hash, with their capabilities listed; approvals are audited. | [05](05-query-and-ir.md) |
| D-36 | Rust with deterministic simulation testing as the correctness backbone. (was P-11) | [06](06-engineering-and-correctness.md) |
| D-37 | Protocol specifications in TLA+, with trace validation against the implementation. | [06](06-engineering-and-correctness.md) |
| D-38 | A custom minimal async executor, deterministic by construction. | [06](06-engineering-and-correctness.md) |
| D-39 | Extension capabilities: pure compute by default; reading other keyspaces, writing, and network access (per host) each need an explicit grant. (was P-12) | [05](05-query-and-ir.md) |
| D-40 | Peer-to-peer sync ships with the cluster release; v1 embedded engines sync to a single node. (was Q-D.1) | [04](04-transactions-consistency-and-sync.md) |
| D-41 | License: Apache-2.0 / MIT. (was Q-D.2) | [README](../README.md) |
| D-42 | 2–3 node clusters run in a clearly labeled crash-fault-only mode (2f + 1; a 2-node cluster tolerates zero faults); client fork/rollback detection stays on. (was Q-D.3) | [04](04-transactions-consistency-and-sync.md) |
| D-43 | Client-device side channels: all cryptographic and key-handling code is constant-time; query-execution timing is endpoint security and out of scope. (was Q-0.2) | [00](00-vision-and-threat-model.md) |
| D-44 | Epoch rotation defaults: member keys daily and on every membership change; delegation keys hourly (deferred by D-177: per epoch in M1); configurable per keyspace. (was Q-1.1) | [01](01-architecture-trust-and-keys.md) |
| D-45 | AEAD suites chosen per domain at creation, no mixing within a keyspace: XChaCha20-Poly1305 and AES-256-GCM-SIV, plus the FIPS suite's AES-256-GCM (D-96). (was Q-1.2) | [01](01-architecture-trust-and-keys.md) |
| D-46 | Key partitioning is explicit in schema (`SEALED BY`, `SEALED BY SUBJECT`); policies not aligned with a partition are labeled advisory or delegate-enforced. (was Q-1.3) | [05](05-query-and-ir.md) |
| D-47 | Storage nodes see a stable, random, opaque domain ID. (was Q-1.4) | [01](01-architecture-trust-and-keys.md) |
| D-48 | Raising a floor on an existing child requires the child admins' acceptance; otherwise the parent can only end the relationship. (was Q-2.1) | [02](02-tenancy-and-recovery.md) |
| D-49 | Operators see only aggregate per-domain usage counters per billing period. (was Q-2.2) | [02](02-tenancy-and-recovery.md) |
| D-50 | **SUPERSEDED by D-228.** Trustees are replaced by proactive re-sharing; the key is never reconstructed. (was Q-2.3) | [02](02-tenancy-and-recovery.md) |
| D-51 | Fixed page size per keyspace; large values chunked into fixed-size chunks. (was Q-3.1) | [03](03-storage-integrity-and-resilience.md) |
| D-52 | Erasure-coding parameters derived from *f* (survive f Byzantine + f crashed/corrupt), operator-overridable. (was Q-3.2) | [03](03-storage-integrity-and-resilience.md) |
| D-53 | Crypto-shredding uses a key-deletion tree; deletion rotates the path to the root and destroys the old root. (was Q-3.3) | [03](03-storage-integrity-and-resilience.md) |
| D-54 | External anchoring uses C2SP tiled transparency logs with witness co-signing. (was Q-3.4) | [03](03-storage-integrity-and-resilience.md) |
| D-55 | Ordering layer orders digests and blinded sets only; storage shards verify full signatures and invalid transactions become deterministic no-ops. Ordering still does a cheap per-transaction session-MAC and cached write-capability check. (was Q-4.1) | [04](04-transactions-consistency-and-sync.md) |
| D-56 | Tentative offline writes in serializable keyspaces: configurable window, default 7 days; afterwards surfaced to the application for explicit resolution. (was Q-4.2) | [04](04-transactions-consistency-and-sync.md) |
| D-57 | Validator delegates are opt-in per keyspace: a delegate quorum co-signs commits after checking plaintext constraints. (was Q-4.3) | [04](04-transactions-consistency-and-sync.md) |
| D-58 | Geo-distribution by domain homing: each domain has a home region with a local ordering layer; residency constraints per domain. (was Q-4.4) | [04](04-transactions-consistency-and-sync.md) |
| D-59 | First SQL subset: core relational, JSON (SQL:2023), graph (SQL/PGQ), and Kontor time-series and vector extensions. (was Q-5.1) | [05](05-query-and-ir.md) |
| D-60 | The IR is a public, versioned interface with compatibility guarantees. (was Q-5.3, stability part) | [05](05-query-and-ir.md) |
| D-61 | All client bindings ship together. (was Q-5.4) | [05](05-query-and-ir.md) |
| D-62 | First-release platforms: Linux (x86-64, ARM64), macOS, Windows, iOS, Android, WASM (browser). (was Q-6.2) | [06](06-engineering-and-correctness.md) |
| D-63 | 1.0 is milestone M2: complete secure multi-model single node on all first-release platforms with all bindings. | [07](07-phasing-and-milestones.md) |
| D-64 | Milestones before 1.0 ship as public, labeled developer previews with no compatibility guarantees. | [07](07-phasing-and-milestones.md) |
| D-65 | Milestones: M0 foundations, M1 secure single node, M2 multi-model and reach (1.0), M3 cluster, M4 geo. | [07](07-phasing-and-milestones.md) |
| D-66 | No ambient authority: every effect (I/O, clocks, randomness, spawning, logging) comes from an explicitly passed capability created only at the composition root; no global or thread-local mutable state. Only exceptions: allocator, stack, CPU time. | [08](08-defended-rust.md) |
| D-67 | Engine crates are `no_std` + `alloc`; only thin host crates link `std`, guarded by Clippy disallowed-methods/types. | [08](08-defended-rust.md) |
| D-68 | `unsafe` is forbidden by default; allowed only with a recorded justification in `UNSAFE.md`, `SAFETY` comments, and Miri coverage. | [08](08-defended-rust.md) |
| D-69 | Dependencies audited with a "no ambient authority" `cargo-vet` criterion; vetted exceptions allowed in host crates behind capability interfaces; build scripts and proc-macros vetted. | [08](08-defended-rust.md) |
| D-70 | No hidden panics in core crates; every failure is a typed error; `panic = "abort"` in release. | [08](08-defended-rust.md) |
| D-71 | No implicit conversions: newtypes for IDs, versions, epochs, units; no `From`/`Into`/`Deref` on security-sensitive types. | [08](08-defended-rust.md) |
| D-72 | Typestate encoding for protocols (transactions, key lifecycle, delegation, recovery, page verification). | [08](08-defended-rust.md) |
| D-73 | Telemetry is a passed capability with no global subscriber; secret types cannot be formatted, so cannot be logged. | [08](08-defended-rust.md) |
| D-74 | The Rust discipline in doc 08 (D-66 to D-73) is named **Defended Rust** and referred to by that name in all Kontor documents and discussions. | [08](08-defended-rust.md) |
| D-75 | Defended Rust: a custom `dylint` lint rejects interior-mutable statics and `thread_local!` in all crates. (was Q-8.1) | [08](08-defended-rust.md) |
| D-76 | Defended Rust: test code may use `unwrap`/`expect`/`panic!`; all other rules still apply. (was Q-8.2) | [08](08-defended-rust.md) |
| D-77 | Keyspaces are SQL schemas; tables inherit mode, retention, and access mode. (was Q-5.2) | [05](05-query-and-ir.md) |
| D-78 | Sealing may be declared inline (`SEALED BY`) or with separate `SEAL` statements; both are equivalent. | [05](05-query-and-ir.md) |
| D-79 | A schema is rejected unless every non-sealed policy is explicitly marked `ADVISORY` or `DELEGATED`. | [05](05-query-and-ir.md) |
| D-80 | ORAM is a keyspace option (`ACCESS OBLIVIOUS`). | [05](05-query-and-ir.md) |
| D-81 | Resealing a table with data is a background re-keying migration; old keys shredded on completion; audited. | [05](05-query-and-ir.md) |
| D-82 | Retention: keyspace default (FOREVER), table may shorten only if marked `NONCRITICAL`. | [05](05-query-and-ir.md) |
| D-83 | Mergeable keyspaces require explicit CRDT column types; plain types are rejected. | [05](05-query-and-ir.md) |
| D-84 | IR encoding: deterministic CBOR (RFC 8949) with a CDDL schema; non-canonical input rejected. (resolves Q-5.3 wire format) | [05](05-query-and-ir.md) |
| D-85 | IR compatibility from 1.0: accept N-2 backward; N+1 forward by negotiation with explicit failure on missing features. | [05](05-query-and-ir.md) |
| D-86 | IR sent to delegates or validators is client-signed; its hash is recorded in the audit log. | [05](05-query-and-ir.md) |
| D-87 | IR has a lossless, human-readable text form. | [05](05-query-and-ir.md) |
| D-88 | Browser storage: OPFS synchronous access handles in a worker, IndexedDB fallback. (was Q-6.4) | [06](06-engineering-and-correctness.md) |
| D-89 | Browser commits are tentative until acknowledged by a storage node. | [06](06-engineering-and-correctness.md) |
| D-90 | Browser engine requests persistent storage and reports refusal to the application. | [06](06-engineering-and-correctness.md) |
| D-91 | Browser device keys at rest are wrapped under a passkey-derived secret (WebAuthn PRF). | [06](06-engineering-and-correctness.md) |
| D-92 | Browsers without WebAuthn PRF hold keys in memory for the session only; re-enroll or recover each visit. (was Q-6.5) | [06](06-engineering-and-correctness.md) |
| D-93 | Cipher suites are identified by a 2-byte (`u16`) registry ID; `0x0000` reserved, `0xFF00`–`0xFFFF` experimental and rejected in release builds. | [09](09-cipher-suites.md) |
| D-94 | Post-quantum levels: ML-KEM-1024 for key encapsulation, ML-DSA-65 for signatures. | [09](09-cipher-suites.md) |
| D-95 | Hash family is part of the suite: BLAKE3 in performance suites, SHA-384/HKDF in the FIPS suite. | [09](09-cipher-suites.md) |
| D-96 | A FIPS-aligned suite built only from NIST-approved algorithms (AES-256-GCM, SHA-384, HKDF, ML-KEM, ML-DSA, Ed25519). | [09](09-cipher-suites.md) |
| D-97 | Hybrid signatures: both components sign identical domain-separated bytes that include the suite ID; valid only if both verify. | [09](09-cipher-suites.md) |
| D-98 | An existing domain can migrate to another suite by background re-encryption and re-signing; old keys shredded; audited. (was Q-9.2) | [09](09-cipher-suites.md) |
| D-99 | Engine PQ library: libcrux ML-KEM/ML-DSA, portable backend, pinned, randomness always passed explicitly. (was Q-9.1) | [09](09-cipher-suites.md) |
| D-100 | FIPS suite provided by a host-side `aws-lc-rs` FIPS provider as a recorded Defended Rust exception; elsewhere the suite is FIPS-aligned, not validated. Not built in M1, where it is FIPS-aligned everywhere (09 §8). | [09](09-cipher-suites.md) |
| D-101 | The pinned PQ library is independently audited before M2 (1.0) exits. | [09](09-cipher-suites.md) |
| D-102 | Default page size 16 KiB, configurable 4–64 KiB per keyspace. | [10](10-page-format.md) |
| D-103 | Merkle-ized B-tree: every child reference carries the child's ciphertext hash; keyspace roots combine into a signed domain commit root. | [10](10-page-format.md) |
| D-104 | Minimal plaintext page header (suite, domain, keyspace, page number, version, epoch, salt); page type and level encrypted. | [10](10-page-format.md) |
| D-105 | Copy-on-write by path copying (now applied per rebuild rather than per commit; see D-115). | [10](10-page-format.md) |
| D-106 | Each transaction carries a plaintext write manifest (keyspace, page, version, hash) so storage nodes can scrub and repair without keys. | [10](10-page-format.md) |
| D-107 | Storage nodes use log-structured segment files indexed by (keyspace, page, version). (was Q-10.2) | [10](10-page-format.md) |
| D-108 | Leaf entry encoding is settled during M0 from benchmarks and simulation data. | [10](10-page-format.md) |
| D-109 | I/O capabilities use `async fn` in traits on the deterministic executor. | [11](11-capabilities.md) |
| D-110 | Components receive narrow, individual capabilities; no context bag. | [11](11-capabilities.md) |
| D-111 | Capabilities are generic parameters (static dispatch). | [11](11-capabilities.md) |
| D-112 | Capabilities handed to extensions, delegates, or sessions are revocable wrappers. | [11](11-capabilities.md) |
| D-113 | Capabilities do not implement `Clone`; sharing authority uses an explicit `share()` method. (was P-13) | [11](11-capabilities.md) |
| D-114 | Thread-per-core executor: one single-threaded deterministic executor per core; work sharded; cross-core messages explicit. (was Q-11.1) | [11](11-capabilities.md) |
| D-115 | Transactions commit encrypted logical write records to an authoritative committed log; tree pages are rebuilt from the log deterministically. Fixes root contention (review finding 1). | [04](04-transactions-consistency-and-sync.md) |
| D-116 | Any member with write keys may rebuild (delegates excluded by D-145); a new root is accepted only when a second independent rebuilder produces the same hash; readers can always fall back to log replay. | [04](04-transactions-consistency-and-sync.md) |
| D-117 | One tree, key set, log, blinding key, and write capability per sealed partition; cross-partition queries merge client-side (review finding 2). | [01](01-architecture-trust-and-keys.md) |
| D-118 | The deletion root is never wrapped under a persistent key; deletions are batched into deletion epochs (default daily) and are "pending" until devices drop the old root and recovery rotates, then "complete"; both audited (review finding 3). | [03](03-storage-integrity-and-resilience.md) |
| D-119 | Devices compromised before a deletion may retain the old root; documented as an "already read" limit. | [00](00-vision-and-threat-model.md) |
| D-120 | Authors also sign an inner plaintext commitment stored inside the encryption; rewrites of history produce cross-checked re-certification records linking old roots to new (review finding 4). | [03](03-storage-integrity-and-resilience.md) |
| D-121 | Page reclamation writes signed tombstones; scrubbing and repair never restore tombstoned pages. | [03](03-storage-integrity-and-resilience.md) |
| D-122 | Per-subject erasure covers rows, index entries, separators (opaque row IDs), and audit pseudonyms; blinded hashes tombstoned; archived blinded-hash residue documented (review finding 5). | [03](03-storage-integrity-and-resilience.md) |
| D-123 | Ordering-layer authentication uses per-replica session keys and MACs with 2f+1 vouching; signatures bind blinded sets, read version, and manifest; transactions failing signature checks cannot cause aborts (review finding 6; refines D-55). | [04](04-transactions-consistency-and-sync.md) |
| D-124 | Strict reads carry a client nonce and get a 2f+1 signed 'latest root' freshness proof; snapshot reads are labeled possibly stale (review finding 7). | [03](03-storage-integrity-and-resilience.md) |
| D-125 | Single-node and crash-only modes have witnesses on by default, plus last-root checkpoints at enrollment and recovery. | [03](03-storage-integrity-and-resilience.md) |
| D-126 | **Hourly windows deferred (D-177); M1 delegates per epoch.** Delegation windows enforced: hourly window sub-keys (delegates never get epoch keys); nodes reject writes under retired epochs or revoked/expired certificates; no re-encryption into delegate windows; column scope requires sealed column groups (review finding 8). | [01](01-architecture-trust-and-keys.md) |
| D-127 | Read audit uses node-signed fetch receipts keyed by session pseudonyms that only the domain can resolve; per-session patterns added to documented leakage (review finding 9). | [03](03-storage-integrity-and-resilience.md) |
| D-128 | Recovery hardening: policy changes need a stricter threshold than recovery, take effect after a delay (default 72 h) with alerts, cannot escrow to the parent or operator, and the root rotates after recovery or suspected compromise (review finding 10). | [02](02-tenancy-and-recovery.md) |
| D-129 | Oblivious (formerly "ORAM") keyspaces claim only hidden reads; writes use one keyspace-wide conflict ID; mechanism set by D-158 (review finding 11). | [03](03-storage-integrity-and-resilience.md) |
| D-130 | Mergeable keyspaces use bounded hybrid logical clocks checked against signed causal history (review finding 12). | [04](04-transactions-consistency-and-sync.md) |
| D-131 | Trusted time is log time: median of 2f+1 replica clocks per log entry; single-node and crash-only modes cross-check against Roughtime servers or witnesses. | [12](12-time-and-operations.md) |
| D-132 | Offline devices use the last seen log time as a floor; expiries are re-checked against log time on reconnect. | [12](12-time-and-operations.md) |
| D-133 | Identity keys rotate yearly and on suspicion; new key signed by old key and a domain admin; logged. | [12](12-time-and-operations.md) |
| D-134 | Compromised nodes are revoked by a signed log entry (operator plus quorum) and removed from the replica set. | [12](12-time-and-operations.md) |
| D-135 | Signatures made before a key's logged revocation remain valid; later ones are rejected. | [12](12-time-and-operations.md) |
| D-136 | Backup restore is forward-only: a signed 'restored to root R' log entry after the current head, never a rewind. | [12](12-time-and-operations.md) |
| D-137 | Rolling upgrades with N-1 wire compatibility; new features activate on quorum readiness signaled via the log. | [12](12-time-and-operations.md) |
| D-138 | Node binaries are reproducible, signed, and published to a transparency log; verified before running. | [12](12-time-and-operations.md) |
| D-139 | Replica-set and f changes use logged joint consensus (old and new quorums agree); TLA+ before M3. | [12](12-time-and-operations.md) |
| D-140 | Versioned online schema migrations: additive changes immediate, rewrites in background; mode changes migrate to a new keyspace. | [12](12-time-and-operations.md) |
| D-141 | Per-principal rate and size limits within domain quotas; backoff and audit on repeated aborts or invalid signatures; admins can suspend write capability. | [12](12-time-and-operations.md) |
| D-142 | **Revised by D-167.** Every leaf entry carries its source log position and author inner-signature hash; readers verify rows against signed log records (second review finding 1). | [04](04-transactions-consistency-and-sync.md) |
| D-143 | Re-certification records require a threshold of domain admins (default 2-of-3). | [03](03-storage-integrity-and-resilience.md) |
| D-144 | **SUPERSEDED by D-163 (doc 14): entry/page layering unsound (third review).** Two-layer encryption: row entries keep the key of the window they were written in; pages are an outer wrapper; rebuilds re-wrap pages but never re-key entries (second review finding 2). | [09](09-cipher-suites.md) |
| D-145 | Only members with full partition keys rebuild trees; delegates never rebuild. | [04](04-transactions-consistency-and-sync.md) |
| D-146 | **Revised by D-170.** Offline records are re-encrypted and re-signed under the current epoch on reconnect, keeping the original inner signature; devices removed meanwhile cannot submit (second review finding 3). | [04](04-transactions-consistency-and-sync.md) |
| D-147 | **SUPERSEDED by D-164 (doc 14): page key underivable by readers (third review, critical).** Page keys mix in a hash of the page plaintext (SIV-style); fresh writes use random salts, rebuilds log-derived salts; the window index is in the page header (second review findings 4 and 10). | [09](09-cipher-suites.md) |
| D-148 | **Revised by D-178 (submitter-signed log manifests).** Two manifests: author-signed log manifests keyed by client sequence number, and rebuilder-pair-signed rebuild manifests; headers carry a blinded partition ID (second review finding 5). | [10](10-page-format.md) |
| D-149 | Each partition log is hash-chained; its head is in the domain commit root and freshness proofs (second review finding 6). | [04](04-transactions-consistency-and-sync.md) |
| D-150 | A separate signed, hash-chained plaintext control log carries node-actionable facts (revocations, reconfiguration, readiness, log time) and no tenant data. | [04](04-transactions-consistency-and-sync.md) |
| D-151 | In tables with a declared subject, log record payloads and inner commitments are under the subject key, so shredding reaches the log (second review finding 7). | [03](03-storage-integrity-and-resilience.md) |
| D-152 | With static recovery codes, the recovery slot is rewritten and tombstoned each deletion epoch and deletion completes when online devices rotate; residual risk (code plus an archived old slot) documented (second review finding 8). | [03](03-storage-integrity-and-resilience.md) |
| D-153 | Reads and rate limits use unlinkable domain-issued session credentials; identity signatures only on writes (second review finding 9). | [12](12-time-and-operations.md) |
| D-154 | Freshness proofs are batched: one signed Merkle root of nonces per interval (default 10 ms) (finding 11). | [03](03-storage-integrity-and-resilience.md) |
| D-155 | Signature validity after revocation is decided by order in the control log, not claimed time; a TrustedTime capability exposes log time (finding 12). | [12](12-time-and-operations.md) |
| D-156 | Range conflicts across leaf splits and merges use blinded leaf-lineage mappings published in rebuild manifests; the resolver maps read sets forward; TLA+ before M1 exits. (was Q-4.6) | [04](04-transactions-consistency-and-sync.md) |
| D-157 | Cross-region transactions are appended to every involved region's ordering log and applied at a deterministically derived position (Calvin-style), without blocking two-phase commit; TLA+ before M4. (was Q-4.5) | [04](04-transactions-consistency-and-sync.md) |
| D-158 | **Deferred to M4 (D-172).** Oblivious reads use single-server lattice PIR over immutable pages, with fixed-shape padded reads and silent handling of failed verification; MVP-ORAM is an M4 research track for large keyspaces. (was Q-3.5) | [03](03-storage-integrity-and-resilience.md) |
| D-159 | Oblivious keyspaces have a soft size limit: tooling warns above a configurable size (default 10 GB) and shows per-read server cost. | [03](03-storage-integrity-and-resilience.md) |
| D-160 | Code lives in a separate repository (proposed `Kontordb/kontor`); this repository remains the spec. | [13](13-m0-plan.md) |
| D-161 | Toolchain pinned to an exact stable Rust version via `rust-toolchain.toml`. | [13](13-m0-plan.md) |
| D-162 | CI on GitHub Actions: Defended Rust checks, no_std target builds, supply-chain checks, tests, and simulation smoke runs per PR; long runs nightly. | [13](13-m0-plan.md) |
| D-163 | Keys (rev 2): tree pages under a per-partition, per-epoch structure key; entries under the epoch entry key (combined with the subject key for subject rows); log pages unwrapped; delegates get structure and entry keys for granted epochs. Replaces D-144. | [14](14-entry-encryption-and-provenance.md) |
| D-164 | Synthetic-IV encryption (rev 2): stored keyed siv; key and IV derived from it (FIPS status per D-181); PRF and associated data specified per suite. Replaces D-147. | [14](14-entry-encryption-and-provenance.md) |
| D-165 | Rebuilds copy entry ciphertext; CRDT merged values encrypted under the end-position epoch (D-179); shreds are log events; rebuilders cross-check write sets against records (rev 2). | [14](14-entry-encryption-and-provenance.md) |
| D-166 | **Withdrawn (rev 2):** no tree horizon in M1; trees kept with path copying; separator residue cleared by rebuilds or explicit deep erasure (see doc 14 §10). | [14](14-entry-encryption-and-provenance.md) |
| D-167 | **Revised by D-226.** Provenance (rev 2): hiding commitments in one per-transaction Merkle tree; ciphertext-independent author content statement; separate submitter statement binds the manifest; CRDT values authenticated by the cross-checked rebuild. | [14](14-entry-encryption-and-provenance.md) |
| D-168 | Currency (rev 2): last-write positions kept inside the encrypted tree, confirmed by the rebuild cross-check, plus verified log tail; collusion residue documented; no node-side map. | [14](14-entry-encryption-and-provenance.md) |
| D-169 | Re-keying (rev 2, refined by D-184 and D-187): re-encrypt entries under fresh per-origin-epoch keys, rebuild or reclaim dependent trees, admin-threshold re-certification, then destroy the old epoch keys themselves. | [14](14-entry-encryption-and-provenance.md) |
| D-170 | Offline and relayed writes (rev 2): re-encrypted under the current epoch; author content statement kept; new submitter statement; data submitted in an epoch belongs to it. | [14](14-entry-encryption-and-provenance.md) |
| D-171 | Page header v2 (rev 2, 140 B): log pages identified by partition, author, sequence, page index; siv on tree pages; member-only rebuild capability; typestate ending in Entry<Verified>. | [14](14-entry-encryption-and-provenance.md) |
| D-172 | **Deferred to M4 (rev 2):** oblivious reads are not part of M1–M3; their design (including D-158) is redone and reviewed in isolation for M4. | [14](14-entry-encryption-and-provenance.md) |
| D-173 | Every partition-log entry records its control-log position and log time; control log has heartbeat time entries; its head is in freshness proofs and witness co-signatures (third review finding 6). | [04](04-transactions-consistency-and-sync.md) |
| D-174 | **SUPERSEDED by D-229.** Read sessions use group-signature-style credentials: unlinkable to nodes, openable by a domain admin threshold for audit; per-principal issuance limits; revocable (finding 7; revises D-153). | [12](12-time-and-operations.md) |
| D-175 | Leaf lineage maps both read-set and write-set leaf IDs to the newest cross-checked generation (finding 8). | [04](04-transactions-consistency-and-sync.md) |
| D-176 | Freshness batches are ordered through consensus: one quorum certificate over one agreed latest root and control-log head per batch (finding 12; revises D-154). | [03](03-storage-integrity-and-resilience.md) |
| D-177 | M1 scope narrowed after the doc-14 review: daily per-partition delegation, in-tree currency, no tree horizon, no oblivious reads before M4; deferred guarantees return only as separately reviewed designs. | [14](14-entry-encryption-and-provenance.md) |
| D-178 | Entry associated data uses author, sequence, page and record indices (known before ordering); manifests and node index keyed per page kind; log manifests submitter-signed; tree-page AD zeroes the siv field. | [14](14-entry-encryption-and-provenance.md) |
| D-179 | Tree pages and CRDT merged values use the epoch of the rebuild's end log position; merged-value blind and AD derived from the log span; merged values of subject rows use subject keys. | [14](14-entry-encryption-and-provenance.md) |
| D-180 | Delegates cannot read subject-sealed rows unless a grant names subjects and includes their secrets (documented residue); grants state that positions reveal write timing. | [14](14-entry-encryption-and-provenance.md) |
| D-181 | The FIPS suite is labeled FIPS-aligned (unique derived key per message) until a CMVP lab position is obtained; no SP 800-38D IV claim. | [14](14-entry-encryption-and-provenance.md) |
| D-182 | Shreds are appended only under an admin shred grant checked via the control log; a shred opens a pending deletion epoch that completes after cross-checked rebuilds pass it; its write set is one per-subject tombstone ID. | [14](14-entry-encryption-and-provenance.md) |
| D-183 | Log entries padded to fixed size classes; Merkle paths stored inside encrypted entries; remaining log leakage (transaction count, size class, timing, author) documented. | [14](14-entry-encryption-and-provenance.md) |
| D-184 | Re-keying re-encrypts each entry under a fresh key for its original epoch, preserving delegation scope. | [14](14-entry-encryption-and-provenance.md) |
| D-185 | Ordering rejects repeated (partition, author, seq); both statements and the submitter's capability are verified before conflicts count; write-set checks cover leaf IDs, detect mismatches, and apply mismatched transactions as no-ops. | [14](14-entry-encryption-and-provenance.md) |
| D-186 | Retained historical epoch keys are leaves of a key-deletion tree with D-118 custody, not wrapped under a long-lived keyspace key. | [14](14-entry-encryption-and-provenance.md) |
| D-187 | Re-keying derives a fresh entry and structure key per epoch from a one-time secret destroyed immediately; each is its own deletion-tree leaf; the deletion-tree root rotates before new leaves after a member removal; recovery-code residue documented for re-keying. | [14](14-entry-encryption-and-provenance.md) |
| D-188 | CRDT merged-value blind and associated data are derived per row from (row ID, rebuild end position). | [14](14-entry-encryption-and-provenance.md) |
| D-189 | A shred's expected write set is its tombstone ID (exempt from row comparison); the mismatch no-op rule applies to every replay, and delegates defer to the next cross-checked tree for subject rows. | [14](14-entry-encryption-and-provenance.md) |
| D-190 | Leaf entries carry author, seq, page and record indices; log-page layout specified with envelope overflow pages; author statements sign the blinded partition ID; blinded-set sizes added to documented leakage. | [14](14-entry-encryption-and-provenance.md) |
| D-191 | A (partition, author, seq) counts as used only after shards verify that transaction's author statement, so invalid submissions cannot burn another author's sequence number. | [14](14-entry-encryption-and-provenance.md) |
| D-192 | Subject key generations: a shred retires the subject's current key generation; later writes for the same subject use a fresh one (found by TLA+ model checking). | [14](14-entry-encryption-and-provenance.md) |
| D-193 | The code repository is `Kontordb/kontor`, private like this one; work lands on `master`. (was Q-13.1) | [13](13-m0-plan.md) |
| D-194 | Log time is milliseconds since the Unix epoch (UTC), encoded as a big-endian `u64`; `kontor-types` defines it as `LogTime`. (was Q-12.1) | [12](12-time-and-operations.md) |
| D-195 | Replay across a completed shred: every rebuild manifest records a per-transaction write-set verdict (applied or no-op). A replayer checks every row it can decrypt and takes the recorded, cross-checked verdict for transactions with rows it cannot decrypt; any contradiction is flagged as rebuilder misbehaviour. A shred completes only after cross-checked rebuilds pass it (D-182), so every such transaction has a verdict. Residual trust is two colluding rebuilders, as in D-168. (was Q-14.2) | [14](14-entry-encryption-and-provenance.md) |
| D-196 | The M0 single-process engine implements all of doc 14 (keys, synthetic IV, rebuilds with merged values and shreds, provenance, currency, re-keying, offline and relayed writes, page format) in single-process form; multi-party parts (MLS, quorum, storage shards) are simulated in-process. | [13](13-m0-plan.md) |
| D-197 | Links between client, storage node and witnesses use TLS 1.3 with the hybrid X25519MLKEM768 key exchange (rustls). The transport protects metadata and peer identity; content is already encrypted and signed end to end. (was Q-15.1) | [15](15-m1-plan.md) |
| D-198 | Group key management uses OpenMLS behind the narrow `kontor-mls` trait, in the `std` host layer. (was Q-15.2) | [15](15-m1-plan.md) |
| D-199 | Kontor writes its own parser for the M1 SQL subset (key-value and core relational), with no parser dependency; it produces the IR, and policy is enforced on the IR. (was Q-15.4) | [15](15-m1-plan.md) |
| D-200 | M1 work starts with W1 (the in-process role split), alongside the confirmation of P-14 to P-40 and the `cargo-vet` audits, since W1 changes no spec decision and adds no dependency. | [15](15-m1-plan.md) |
| D-201 | Labelled inputs are encoded injectively: the label and each part as a `u64` big-endian length followed by the bytes. KDF key material is a `u64` count followed by the 32-byte keys. This defines `\|\|` in docs 09 and 14 wherever a part has variable length. (was P-14) | [09](09-cipher-suites.md) §6 |
| D-202 | Per-suite mapping. BLAKE3 suites: KDF is `derive_key` with the label as context string over key material then encoded parts; PRF is keyed BLAKE3 over the encoding. FIPS suite: PRF is HMAC-SHA-384 over the encoding, truncated to 32 bytes; KDF is HKDF-SHA-384 with no salt, key material as IKM, and the encoding as info. (was P-15) | [14](14-entry-encryption-and-provenance.md) §3 |
| D-203 | Signature contexts: add `submit` for submitter statements (doc 14 §5). ML-DSA's FIPS 204 context string is empty, because domain separation is inside the signed bytes. (was P-16) | [09](09-cipher-suites.md) §3 |
| D-204 | Page sizes are powers of two from 4 KiB to 64 KiB (4, 8, 16, 32, 64 KiB). (was P-17) | [10](10-page-format.md) §1 |
| D-205 | Page format version 1 is the doc 14 §9 header. Log and tree pages are told apart by the author ID: the all-zero author is reserved, so a non-zero author marks a log page; fields a page kind does not use must be zero. (was P-18) | [14](14-entry-encryption-and-provenance.md) §9 |
| D-206 | Keys and separators are at most 512 bytes, so internal pages keep a fan-out of at least six at 4 KiB. (was P-19) | [10](10-page-format.md) §2.2 |
| D-207 | A record leaf entry also carries the epoch the record was submitted in, because the entry key and associated data depend on it (8 bytes on top of the doc 14 §4 overhead). (was P-20) | [14](14-entry-encryption-and-provenance.md) §4 |
| D-208 | Record operations: put, delete, counter add (the first CRDT), and shred. A shred record names the subject by its blinded tag and generation, never by the subject identifier. (was P-21) | [14](14-entry-encryption-and-provenance.md) §4 |
| D-209 | Record entries have two layers: an outer layer under `N_e` holding the subject tag and generation, the Merkle path, and the payload; for subject rows the payload (record and blind) is sealed again under `N_e,s` with the same associated data. Readers learn which subject key to use without it being visible to storage nodes. (was P-22) | [14](14-entry-encryption-and-provenance.md) §2–§3 |
| D-210 | `record_index` counts records across the whole transaction, so it is also the record's Merkle leaf index. (was P-23) | [14](14-entry-encryption-and-provenance.md) §3 |
| D-211 | Entry size classes are powers of two from 128 bytes, capped at the largest outer plaintext a leaf holds next to a maximum-length key; values larger than that wait for chunk pages (D-51). (was P-24) | [14](14-entry-encryption-and-provenance.md) §2 |
| D-212 | Log page layout: the envelope fills pages first; each entry goes on the current page if it fits, otherwise the next; entries never straddle pages. Readers reject any other layout. (was P-25) | [14](14-entry-encryption-and-provenance.md) §2 |
| D-213 | The author content statement also signs the transaction kind (serializable, mergeable, shred) and the record count. (was P-26) | [14](14-entry-encryption-and-provenance.md) §5 |
| D-214 | The commitment tree has RFC 9162 shape, with interior nodes `H("kontor/v1/merkle-node" || left || right)` over leaves `c_i`. (was P-27) | [14](14-entry-encryption-and-provenance.md) §5 |
| D-215 | The submitter statement is stored in the log manifest, not in the log pages, because the manifest lists the pages' hashes; a transaction still carries two hybrid signatures. (was P-28) | [14](14-entry-encryption-and-provenance.md) §5 |
| D-216 | Engine metadata (control entries, commits, accepts, key trees, rewrites, tombstones) is written as frames: sequentially numbered records split over page-sized slots, each slot checksummed with `H(kontor/v1/frame ‖ slot)`, written to every mirror. Recovery applies frames in id order up to the first incomplete one; frames after it are discarded by a void marker numbered past every id seen, so ids are never reused (reuse lets a partial old frame merge with a new one, as the `SingleNodeCommit` model shows). (was P-29) | [03](03-storage-integrity-and-resilience.md) §3 |
| D-217 | The engine is crash-only: any I/O error while writing poisons it, and it must be reopened; a commit is acknowledged only after its frame is synced on every mirror and applied. (was P-30) | [03](03-storage-integrity-and-resilience.md) §3 |
| D-218 | Rollback detection at open against a caller-held checkpoint (control head, and each partition's log head and chain hash), per D-125. (was P-31) | [03](03-storage-integrity-and-resilience.md) §2 |
| D-219 | Trees split only and keep empty leaves; split leaves are packed to three quarters, so rebuilds stay deterministic. (was P-32) | [14](14-entry-encryption-and-provenance.md) §6 |
| D-220 | The control log's entry set (genesis, add, revoke, shred grant, partition, rotate, heartbeat, shred complete) and its encoding. (was P-33) | [14](14-entry-encryption-and-provenance.md) §7 |
| D-221 | Log time is the median of the readable wall clocks (the node's own and any witnesses), never below the last log time; readings more than 5 s apart count as disagreements. (was P-34) | [12](12-time-and-operations.md) |
| D-222 | Tombstone IDs take the input `tag ‖ generation`. (was P-35) | [14](14-entry-encryption-and-provenance.md) §6 |
| D-223 | Recovery scrubs every frame slot it relies on and every page the recovered state references onto each mirror lacking a valid copy; scrub and read-repair copies are synced, since a repair lost in a crash leaves one copy. (was P-36) | [03](03-storage-integrity-and-resilience.md) §4 |
| D-224 | Read faults can be transient, so before declaring a page lost the engine re-reads its copies, and before voiding frames recovery re-reads the mirrors. The checkpoint is checked before recovery writes anything, so a recovery that falls short never voids what it could not read; callers reopen a few times before treating `Rollback` as an attack. Every recovery scan also re-reads, in the same pass, each position that looks like a transient fault (bytes that parse as neither page nor frame slot, or bytes the mirror already holds elsewhere, as a stale read serves), and retries reads that fail with a device error. Found by the engine simulation: a stale read on one mirror and bit rot on the other made recovery void an acknowledged commit; a stale read hid the only surviving slot of a frame abandoned in a crash, so recovery reused its id and the next open voided seven acknowledged commits; and one transient device error failed whole opens. (was P-37) | [03](03-storage-integrity-and-resilience.md) §4 |
| D-225 | Settles Q-10.1 from the M0 benchmarks: leaf entries keep full keys (no prefix compression, which saved 0–13% of leaf pages and only for structured keys with small values), and values are inline up to the leaf limit (D-211), with chunk pages (D-51) only for values a leaf cannot hold. Packed value pages are a later option for large-value workloads. (was P-38) | [10](10-page-format.md) §7; `kontor-bench/BENCHMARKS.md` |
| D-226 | Revises D-167 for self-submitted transactions, from the M0 baseline (`bench/baseline/BASELINE.md`): when the author submits its own transaction, the content statement is not signed on its own; the author's submitter statement, which signs `H(content statement) \|\| H(manifest)`, covers it, so one hybrid signature (about 3.4 KB, and its verification) is saved per transaction. Statement hashes are `H(message \|\| signature)` when signed and `H(message)` when self-submitted, length-framed so they cannot collide. Only the author can submit such a statement. When its pages are re-encrypted and resubmitted by someone else (re-keying §7, a relay §8), the new manifest carries the author's original submitter statement and the original manifest hash (an author proof), which still proves authorship because the statement is unchanged. Relayed and queued offline writes keep a signed statement. Measured: commit CPU down about 30%, and with the log pages embedded in the commit frame (an engine layout choice), space down 34%. (was P-39) | [14](14-entry-encryption-and-provenance.md) §5, §7, §8 |
| D-227 | Sets the M0 exit criterion's seed target from measured throughput (about five minutes per 3,000 seeds on one machine): every change to the engine or the simulator passes 9,000 seeds (three ranges of 3,000, starting at 0, 1,000,000 and 2,000,000) and the regression seeds; the nightly workflow runs 3,000 fresh seeds in its own range and validates 8 traces against the TLA+ model. Every seed that ever failed joins the regression seeds, with what it found. (was P-40) | [13](13-m0-plan.md) §6 |
| D-228 | The recovery key is split with plain Shamir sharing. When trustees or the policy change, a member's device makes a new recovery key and sends out new shares, so nothing is re-shared or reconstructed. Replaces the re-sharing of D-50. (was Q-15.3) | [15](15-m1-plan.md) |
| D-229 | Read sessions use one-time passes that an admin issues in batches. Nodes check that a pass is valid but not whose it is; admins can look that up. Replaces the group signatures of D-174, for which there is no production-ready post-quantum scheme. | [12](12-time-and-operations.md) |
| D-230 | Machines identify themselves on links (D-197) with Ed25519 keys as raw public keys (RFC 7250), without certificates. The key exchange is X25519MLKEM768 only. A client accepts only the node it dials; a node only the clients it was started with, until W4 and W5 put them in the control log. | [15](15-m1-plan.md) §9.5 |
| D-231 | Clients, not the storage node, sign the log heads that witnesses cosign (D-54, D-125), with an Ed25519 key all of the domain's clients hold. Each has verified the history it signs, so a node can advance no witness. The tree's leaves are the log's frames in order. ML-DSA-44 cosignatures, which C2SP recommends, come later. | [15](15-m1-plan.md) §9.6 |
| D-232 | A parent's floor is a signed offer that one admin of the child adds to the child's control log, like any other entry. The stricter thresholds of D-128 apply to recovery policies (W6). Ending the relationship also takes the parent's signature, so a child cannot leave to get below its floor. | [15](15-m1-plan.md) §9.7 |
| D-233 | Keys shared with another domain are wrapped with ML-KEM-1024 and the suite's KDF and synthetic-IV encryption, instead of HPKE ([09](09-cipher-suites.md) §4): both ends are Kontor, and no HPKE suite has Kontor's KDF. The control log records each share, but not the wrapped keys: the key that opens them is kept. | [15](15-m1-plan.md) §9.7 |
| D-234 | A domain has one MLS group, with the suite `MLS_256_MLKEM1024_AES256GCM_SHA384_MLDSA87`. OpenMLS runs on Kontor's own primitives instead of its bundled ones. MLS signs with ML-DSA-87 alone; the control-log entry around each message carries the hybrid signature (D-97). | [15](15-m1-plan.md) §9.8 |
| D-235 | Epoch keys are random and sent to the group, instead of derived from MLS secrets. New members need the old keys sent to them anyway, so all keys travel one way. | [15](15-m1-plan.md) §9.8 |
| D-236 | Changing the recovery plan takes an admin and the holders it takes to recover. Only admins replace the recovery key. | [15](15-m1-plan.md) §9.9 |
| D-237 | Storage nodes refuse control entries dated later than their own log time. Otherwise an admin could skip the delay on recovery changes (D-128). | [15](15-m1-plan.md) §9.9 |
| D-238 | Read receipts are batched into the log, which witnesses cosign, instead of being signed one by one (D-127). A crash can lose up to a minute of them. | [15](15-m1-plan.md) §9.10 |
| D-239 | The statements that define a domain's tables are rows of their own partition. The control log holds an admin's signature on which version counts, so members can read them but not change them. | [15](15-m1-plan.md) §9.11 |
| D-240 | Partitions for some members only (D-46) belong to a child domain, which has its own group, keys and recovery. | [15](15-m1-plan.md) §9.11 |
| D-241 | A transaction uses one partition. Reads outside of one can use all, as of one moment. | [15](15-m1-plan.md) §9.11 |
| D-242 | A shred is complete once an admin's device has destroyed the key and replaced the recovery slot. Other devices destroy it when they follow the log. Replaces that part of D-118, where one offline device could hold a deletion up forever. | [16](16-review-package.md) §6 |
| D-243 | The external security review is no longer an M1 exit criterion. No third-party review is planned for now. Until there is one, reviews by AI agents told to attack the design stand in; they are not called audits. Every release says that nobody outside the project has reviewed it. | [15](15-m1-plan.md) §9.13 |
| D-244 | A client may be given its device's clock. Then the time it uses for steps that depend on time, such as shredding expired retention periods, recovery delays and the time of control entries, is the node's but no more than an hour past the device's. A node whose clock is ahead can hold such steps back but not bring them forward. | [15](15-m1-plan.md) §9.16 |
| D-245 | A restore names the admins it replaces and revokes them in the same control entry. For 72 hours after it, only another restore can revoke the admin it made. | [15](15-m1-plan.md) §9.16 |
| D-246 | A recovery holder that is a device names the principal whose device it is. Once that principal is revoked, nothing the holder approves counts, and slots made from then on give it no share. Removing a member makes a new slot. | [15](15-m1-plan.md) §9.16 |
| D-247 | A data subject has a kind and a typed value. `SEALED BY SUBJECT (column) AS kind` names the kind; tables that name the same kind share subjects, and a table that names none has a kind of its own. Retention periods are named apart from subjects. | [15](15-m1-plan.md) §9.16 |
| D-248 | A table can have data subjects and a retention. Its rows are sealed for their subject and period together, and a roster sealed the same way lists which subjects wrote in each period. When a period ends, each subject on its roster moves its current rows on and its old period is shredded; forgetting a subject shreds every period of it that still has a secret. | [15](15-m1-plan.md) §9.15 |
| D-249 | Witnesses also speak the C2SP protocol over HTTP. A Kontor witness serves plain HTTP when asked; a client reaches any C2SP witness by its verifier key and URL, over HTTP or HTTPS with Mozilla's roots. Cosignatures are signed, so the connection need not be trusted. | [15](15-m1-plan.md) §9.6 |
| D-250 | M2 is built in full, as doc 07 lists it; nothing in it moves to 1.x. | [17](17-m2-plan.md) §2 |
| D-251 | M2 builds are published as `1.0.0-rc.N` release candidates after AI red-team rounds; `1.0.0` waits for the external audit (with D-101). Formats freeze at `rc.1`. | [17](17-m2-plan.md) §2 |
| D-252 | Every first-release platform runs natively in CI on every push. | [17](17-m2-plan.md) §2 |
| D-253 | Language packages are attached to GitHub releases, not published to public registries, until the name is cleared. | [17](17-m2-plan.md) §2 |

## Encryption subsystem status

Doc 14 revision 4 (D-163 to D-172, D-177 to D-192). The last two reviews
found no critical issues; revision 4 fixes the remaining majors. TLA+ models
of rebuild cross-checking, shreds, dedup, and key custody pass
([tla/](../tla/README.md)); W4–W6 are unblocked.

## Proposed

P-54 to P-58, in [17](17-m2-plan.md) §8: the WASM runtime, JavaScript
bindings, platform keystores, the browser transport, and differential testing.

## Open questions

- Q-14.1: Full-rebuild and deep-erasure cadence, from M0 benchmarks ([14](14-entry-encryption-and-provenance.md)). M0 measured the costs (`kontor-bench/BENCHMARKS.md`): a full rebuild is about 25 s per million rows per member, an incremental one about 60 us per new row, and reads slow by about 2 us per unrebuilt transaction; the cadence is for M1.
