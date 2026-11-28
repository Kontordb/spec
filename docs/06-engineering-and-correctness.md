# 06 — Engineering and Correctness

Status: **Draft**. Approach decided (D-36, D-37, D-38).

## 1. Goal

The most reliable system that is still practical to build and fast to run.
Full formal verification of the implementation is **not** the primary
strategy (D-11): proofs about a model can drift from the code, and verified
code tends to be slow.

## 2. Language: Rust

- Memory safety removes the largest class of security bugs (A4).
- Runs on every target platform. **First-release platforms (D-62):** Linux
  (x86-64, ARM64), macOS, Windows, iOS, Android, and WASM in the browser.
- All code is written in **Defended Rust**: no ambient authority and
  strongly intentional code; see
  [08](08-defended-rust.md). Engine crates are `no_std`; `unsafe` is
  forbidden unless explicitly justified (D-66 to D-73).

## 3. Deterministic simulation testing (DST)

The backbone of correctness, in the style of FoundationDB and TigerBeetle.

- **All nondeterminism goes through capabilities** (D-66): disk I/O,
  network, clocks, randomness, and task scheduling. Because engine crates
  are `no_std`, this is enforced by construction, not convention.
- The whole cluster, including clients, runs in one process under a seeded
  simulator. Any failure replays exactly from its seed.
- **Injected faults**: crashes, torn and misdirected writes, bitrot, lying
  `fsync`, partitions, reordering, clock skew, and **Byzantine nodes** that
  equivocate, forge, withhold, or replay.
- Continuous large-scale runs, measured in simulated machine-years per week.

## 4. Protocol specifications checked against real code

- Consensus, replication, epoch rotation, delegation, recovery, and sync are
  specified in **TLA+ (D-37)** and model-checked.
- **Trace validation**: execution traces from the real Rust code under DST
  are checked against the specification. This closes most of the
  "code doesn't match the proof" gap without proving the code itself.
- Honest limit: this covers paths the simulator explores. It is strong
  evidence, not proof.

## 4.1 Async runtime (D-38)

A custom, minimal async executor, deterministic by construction, is used in
both production and simulation, so the tested runtime is the shipped runtime.
Dependencies must not spawn their own threads or perform their own I/O.

## 5. Other assurance

- Fuzzing (coverage-guided) for every parser and decoder: SQL, IR, wire
  protocol, page format, MLS messages.
- `loom` (or equivalent) for concurrency primitives.
- Differential testing of query results against reference engines (for
  example PostgreSQL and SQLite) on the supported SQL subset.
- Cryptography from audited libraries only (no custom primitives). Protocol
  compositions are reviewed externally.

## 6. Supply chain

- Minimal dependency set, vetted (`cargo-vet`, `cargo-deny`).
- Reproducible builds, an SBOM, and signed releases.
- Dependency updates go through review and simulation like any other change.

## 7. Open questions

- Q-6.4: Persistent storage backend for the browser engine (for example OPFS)
  and its durability guarantees.
