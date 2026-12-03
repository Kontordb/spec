# 15 — M1 Implementation Plan

Status: **Draft**. Implements milestone M1 from
[07](07-phasing-and-milestones.md) §4: a secure single node, published as a
developer preview. Builds on the M0 code in
[`Kontordb/kontor`](https://github.com/Kontordb/kontor) and keeps the setup,
CI checks and Defended Rust rules of [13](13-m0-plan.md) §1–§3.

## 1. Starting point

M0 delivers a single-process engine (`kontor-kv`) in which the client and
the storage role share one address space: the engine signs, encrypts and
verifies, and also orders transactions (`check_tx`, the storage-node
checks before ordering) and writes them to its mirrors. It has the
committed log, deterministic rebuild with a cross-check, verified reads,
re-keying, per-subject shredding, a control log of principals and
partitions, and crash recovery that passes simulation with disk faults
and validates against the TLA+ commit model. M0 baseline figures are in
`bench/baseline/BASELINE.md`.

M1 separates the two roles across a network, adds the tenancy and key
management that make the client side real, and proves in simulation that a
Byzantine storage node is detected.

## 2. Workspace additions

| Crate | `std`? | Purpose | Decisions |
|-------|--------|---------|-----------|
| `kontor-wire` | `no_std` | Client–node protocol messages and their codec; versioned, length-framed, fuzzed like the page codec | D-6, D-84 |
| `kontor-node` | `no_std` | The untrusted storage node: ordering checks, conflict detection over blinded identifiers, the committed log on its mirrors, serving pages and proofs. Holds no keys | D-6, D-13, D-115 |
| `kontor-client` | `no_std` | The client engine: keys, encryption, signing, verification, rebuilds, query execution. What `kontor-kv` is today, minus ordering and storage | D-6, D-14 |
| `kontor-domain` | `no_std` | Domains, nesting, floors, membership, recovery policies; the control log moves here | D-21–D-27, D-48, D-50 |
| `kontor-mls` | depends on Q-15.2 | Group key management behind a narrow trait, so the MLS implementation can be replaced | D-24, D-44 |
| `kontor-ir` | `no_std` | The public query IR (draft) and its encoding | D-60, D-84–D-87 |
| `kontor-sql` | `no_std` if the parser allows | Key-value and core relational SQL front-end to the IR | D-59 |

`kontor-sim` gains a simulated network (drops, delays, reordering,
duplication, partitions) and an adversarial storage node; `kontor-host-std`
gains the `Dialer`/`Listener` capabilities ([11](11-capabilities.md) §2.4)
over a real transport (Q-15.1). `kontor-kv` stays as the single-process
composition of client and node, for tests and benchmarks.

## 3. CI additions

1. macOS joins the test matrix (M1 platform).
2. The simulation smoke run and the nightly run cover the networked
   composition as well as the single-process one, with the seed targets
   of P-40.
3. The Byzantine scenarios of §5 run on every PR (they are deterministic
   tests, not random seeds).
4. Fuzzing covers `kontor-wire` and `kontor-ir` decoders.
5. Nightly TLA+ adds the client–node model of W9.

## 4. Workstreams

Ordered by dependency. Each item ends in one or more reviewable PRs.

| # | Workstream | Delivers | Depends on |
|---|-----------|----------|------------|
| W1 | Role split | `kontor-node` and `kontor-client` extracted from `kontor-kv`, talking through an in-process channel; `kontor-kv` becomes their composition; every M0 test and simulation seed still passes | — |
| W2 | Wire and network | `kontor-wire`; simulated network in `kontor-sim`; `kontor-host-std` transport (Q-15.1); client and node in separate processes | W1 |
| W3 | Freshness and forks | Client-side defences of [03](03-storage-integrity-and-resilience.md) §2.1–§2.2: per-client highest version and regression rejection, checkpoints at enrollment and recovery, witness co-signing (C2SP protocol, D-54, D-125), signed-root gossip between clients | W2 |
| W4 | Domains | Domain primitive with nesting, parent access only by the child's grant, floors and their acceptance (D-21–D-23, D-48); the control log becomes the domain's | W1 |
| W5 | Group keys | MLS (D-24) behind `kontor-mls`; epoch rotation daily and on membership change, delegation keys hourly (D-44); `SEALED BY` partitions (D-46) | W4, Q-15.2 |
| W6 | Recovery | Per-kind defaults (D-25), no data until a verified recovery path exists (D-26), liveness checks (D-27), proactive re-sharing without reconstructing the key (D-50) | W4, W5, Q-15.3 |
| W7 | Audit | Audit log of every operation including reads, encrypted to the domain (D-15); optional external anchoring, off by default (D-16) | W2, W4 |
| W8 | Query | Public IR draft (D-60) and `kontor-sql` for key-value and core relational SQL (D-59, partial); policy enforcement where [05](05-query-and-ir.md) §3 places it | W1, Q-15.4 |
| W9 | Specifications | TLA+ model of client, node and witness: a Byzantine node may forge, withhold, replay, fork or roll back; honest clients detect each. Trace validation from the networked simulation | W2 (traces), otherwise parallel |
| W10 | Review package | Write-ups of the key hierarchy, recovery and shredding designs for the first external security review | W5, W6 |

History and shredding (D-17, D-18, D-53) and strict serializable
transactions over blinded identifiers (D-13) exist in single-process form
after M0; W1 and W2 carry them across the split, and W9 checks them there.

## 5. M1 exit criteria

From [07](07-phasing-and-milestones.md) §4, made concrete:

- In simulation, a storage node that does each of the following is
  detected by an honest client, with a deterministic test per behaviour:
  - **forging:** a page, proof, signature or log entry that does not
    verify;
  - **withholding:** dropping a committed transaction, a page, or
    responses (detected as missing data or as a liveness failure, never
    as an older state accepted as current);
  - **replaying:** an old transaction, page or root served as current;
  - **forking:** different histories to different clients (detected
    through witnesses or gossip, D-125);
  - **rolling back:** a root older than one the client has seen.
- The networked composition passes the P-40 seed targets, with network
  faults added to disk faults.
- The client–node TLA+ model checks, and networked simulation traces
  validate against it.
- macOS runs the full test suite in CI.
- The external review of the key hierarchy, recovery and shredding designs
  has started, with the W10 package as its input.

## 6. Before M1 starts

- The M0 proposals P-14 to P-40 are confirmed or revised.
- The `cargo-vet` exemptions left from M0 are audited or justified: M1
  adds network, MLS and SQL dependencies, so the backlog should not grow
  on top of an unaudited base.

## 7. Risks

| Risk | Mitigation |
|------|------------|
| The role split changes every engine path at once | W1 keeps an in-process channel and the existing simulation; nothing moves over a network until every M0 seed passes on the split |
| MLS implementations are large, `std`-only and heavy on dependencies | Keep MLS behind `kontor-mls` with a narrow trait; choose the implementation deliberately (Q-15.2) |
| Witness and gossip designs add moving parts to a single-node preview | W9 models them before W3 lands; witnesses use an existing protocol (C2SP) |
| Query work grows into M2's multi-model scope | M1 takes key-value and core relational SQL only; JSON, graph, time series and vectors stay in M2 |
| Scope creep into M3 (cluster) | M1 has one storage node; replication across nodes waits for M3 |

## 8. Open questions

- **Q-15.1 Transport.** How client, node and witnesses authenticate and
  encrypt links. Candidates: TLS 1.3 with a hybrid post-quantum key
  exchange, or the Noise framework with a hybrid handshake. The link
  carries only data that is already encrypted and signed end to end, so
  the transport protects metadata and peer identity, not content.
- **Q-15.2 MLS implementation.** Which RFC 9420 implementation, with what
  cipher suites (post-quantum or hybrid where available), and whether it
  runs in `no_std`.
- **Q-15.3 Secret sharing for recovery.** The threshold scheme for
  recovery shares and proactive re-sharing (D-50): for example Shamir
  sharing with verifiable re-sharing, or a threshold scheme the MLS group
  can operate.
- **Q-15.4 SQL parser.** Write a parser for the M1 subset, or adopt an
  existing one and confine it behind the IR.
