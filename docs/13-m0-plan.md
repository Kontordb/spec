# 13 — M0 Implementation Plan

Status: **Draft**. Setup decided (D-160 to D-162, D-193). Implements milestone M0
from [07](07-phasing-and-milestones.md) §4.

## 1. Setup

- **Repository (D-160, D-193).** Code lives in a separate repository,
  [`Kontordb/kontor`](https://github.com/Kontordb/kontor). This repository
  remains the specification; code commits reference decision IDs.
- **Toolchain (D-161).** `rust-toolchain.toml` pins an exact stable Rust
  version, bumped deliberately in its own PR (reproducible builds, D-138).
- **CI (D-162).** GitHub Actions. Every PR runs the checks in §3; longer
  simulation runs nightly.

## 2. Workspace layout

| Crate | `std`? | Purpose | Decisions |
|-------|--------|---------|-----------|
| `kontor-types` | `no_std` | Newtypes: `DomainId`, `KeyspaceId`, `PartitionId`, `PageNo`, `Version`, `Epoch`, `Window`, `Bytes`, `LogTime` | D-71 |
| `kontor-caps` | `no_std` | Capability traits ([11](11-capabilities.md)), `Revocable`, attenuations | D-66, D-109–D-114 |
| `kontor-exec` | `no_std` | Deterministic single-threaded executor, one per core | D-38, D-114 |
| `kontor-crypto` | `no_std` | `CipherSuite` trait; suites `0x0001`, `0x0002`; FIPS-aligned `0x0003` algorithms (validated provider comes later, D-100); hybrid signatures; label registry; synthetic-IV encryption and key derivation ([14](14-entry-encryption-and-provenance.md) §2–§3) | D-93–D-99, D-163, D-164 |
| `kontor-page` | `no_std` | Page header and body codec; typestate `RawPage → Page<Verified> → Page<Opened> → Entry<Sealed> → Entry<Opened> → Entry<Verified>` ([14](14-entry-encryption-and-provenance.md) §9); child references | D-102–D-108, D-148, D-171 |
| `kontor-kv` | `no_std` | Single-process engine: committed log, deterministic rebuild, Merkle-ized B-tree, verified reads; all of doc 14 in single-process form | D-115, D-142, D-149, D-196 |
| `kontor-sim` | `std` | Seeded simulator; fault-injecting `BlockStore`, clocks, entropy | D-36 |
| `kontor-host-std` | `std` | Linux and macOS capability implementations; composition root | D-67 |
| `kontor-lints` | `std` | `dylint` lint for interior-mutable statics and `thread_local!` | D-75 |
| `xtask` | `std` | CI helpers: `UNSAFE.md` check, no_std target builds | D-68 |

Also at the repository root: `tla/` (specs), `UNSAFE.md` (empty at start),
`deny.toml`, `supply-chain/` (`cargo-vet`, including the "no ambient
authority" criterion, D-69), and `clippy.toml` plus `[workspace.lints]`
(08 §7).

## 3. CI checks (every PR)

1. `cargo fmt --check`.
2. `cargo clippy` with the workspace lint baseline, denying warnings.
3. **`no_std` enforcement:** core crates build for `thumbv7em-none-eabi`
   and `wasm32-unknown-unknown`.
4. `dylint` statics lint; `xtask unsafe-check` against `UNSAFE.md`.
5. `cargo deny`, `cargo vet`, `cargo audit`.
6. Unit tests and known-answer tests (NIST ACVP, Wycheproof vectors).
7. **Simulation smoke run:** a fixed number of seeds; any failure prints
   its seed for exact replay.
8. Short fuzzing runs on the page codec and suite decoders.

Nightly: long simulation runs, long fuzzing runs, Miri on any crate
listed in `UNSAFE.md`, TLA+ model checking, and validation of simulator
traces against the TLA+ commit model (D-37).

## 4. Workstreams

Ordered by dependency. Each item ends in one or more reviewable PRs.

| # | Workstream | Delivers | Depends on |
|---|-----------|----------|------------|
| W1 | Guardrails | Workspace, toolchain pin, lint baseline, `deny`/`vet` config, `UNSAFE.md`, CI pipeline (§3 items 1–5) | — |
| W2 | Types and capabilities | `kontor-types`, `kontor-caps` | W1 |
| W3 | Executor and simulator | `kontor-exec`, `kontor-sim` with disk, clock, and entropy faults | W2 |
| W4 | Cryptography | `kontor-crypto`: suites, hybrid signatures, KDF labels, known-answer tests, constant-time review checklist | W2 |
| W5 | Page format | `kontor-page`: codec, typestate, fuzzers | W4 |
| W6 | Engine | `kontor-kv`: committed log, deterministic rebuild, verified reads, crash recovery | W3, W5 |
| W7 | Specifications | `tla/SingleNodeCommit.tla`, `tla/PageVersioning.tla`, `tla/Rebuild.tla`; trace export from `kontor-sim` | W3 (traces), otherwise parallel |
| W8 | Benchmarks | Leaf encoding experiments; settles Q-10.1 | W6 |

**Progress (December 2026).** W1–W7 are implemented in `Kontordb/kontor`:
all crates of §2 including `kontor-host-std` and the `dylint` statics
lint, the CI of §3 with a nightly workflow, and the W7 models
(`SingleNodeCommit`, `PageVersioning`, `Rebuild`), each also run with a
rejected rule that must fail, plus frame-level trace validation of the
engine against `SingleNodeCommit`. Choices the spec left open are
proposals P-14 to P-40 in [decisions](decisions.md). W8 measured leaf
encodings (proposed resolution of Q-10.1: P-38) and rebuild costs, which
inform Q-14.1 (`kontor-bench/BENCHMARKS.md`). A baseline against SQLite,
RocksDB, LMDB, redb, PostgreSQL and a three-node etcd cluster
(`bench/baseline/BASELINE.md`) led to caches of opened tree pages and
verified statements, and to P-39 (one signature for self-submitted
transactions), with the log pages embedded in the commit frame. On a cloud machine, Kontor's durable commits (0.74 to 1.04 ms) and
point reads (10 to 36 us) come out ahead of PostgreSQL and etcd, though
Kontor has no network hop yet. Two gaps remain and are accepted for M0
rather than changed in the spec. Scans cost 4 to 5 times PostgreSQL's
per row, nearly all of it the per-row decryption and commitment check of
doc 14 §5. Space is 6 to 11 times the others', because each transaction
takes a 16 KiB slot for its signed manifest and log page. The seed
target for the first exit criterion is proposed as P-40.

**Unblocked:** doc 14 revision 4 passed review and its TLA+ models
([tla/](../tla/README.md)) pass, so W4–W6 may proceed alongside W1–W3 and
W7. The existing models seed W7.

## 5. First PRs

1. Empty workspace, pinned toolchain, `[workspace.lints]`, `clippy.toml`,
   CI running fmt and clippy.
2. `deny.toml`, `cargo-vet` initialization and ambient-authority criterion,
   `UNSAFE.md`, `xtask unsafe-check`.
3. `kontor-types` with the first newtypes, plus `no_std` target builds in CI.
4. `kontor-caps` traits (sketch in doc 11) with doc tests.
5. `kontor-exec` minimal executor plus a deterministic test harness.
6. `kontor-sim` seeded `BlockStore` with torn-write and bitrot injection.

## 6. M0 exit criteria

From [07](07-phasing-and-milestones.md) §4, made concrete:

- The single-process encrypted, verified store passes continuous
  simulation with disk faults (crashes, torn and misdirected writes,
  bitrot, lying `fsync`), with no safety violation across a target number
  of seeds (proposed: 9,000 per change and 3,000 fresh nightly, P-40).
- Every page read in tests goes through `Page<Verified>`, and only
  `Entry<Verified>` reaches query execution; there is no other decrypt path (checked by API design and review).
- All suite known-answer tests pass; the page format and suite identifiers
  pass review.
- CI enforces all Defended Rust rules (§3).
- TLA+ models for single-node commit, page versioning, and rebuild are
  model-checked, and simulator traces validate against them.
- Q-10.1 is settled from benchmark data.

## 7. Risks

| Risk | Mitigation |
|------|------------|
| `libcrux` API churn and advisories | Pin versions; wrap behind `CipherSuite`; `cargo audit` in CI |
| `async fn` in `no_std` traits is unergonomic | Prototype in W2–W3 before other crates depend on it |
| `dylint` maintenance burden | Keep the lint small; fall back to an `xtask` source scan if needed |
| Simulator design takes longer than planned | W3 starts immediately after W2; the engine (W6) does not start until it exists |
| Scope creep into M1 (networking, MLS, domains) | M0 is single-process only; anything else waits for M1 |

## 8. Open questions

None outstanding.
