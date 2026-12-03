# 08 — Defended Rust

Status: **Draft**. Principles decided (D-66 to D-76).

**Defended Rust** is the name for the Rust discipline every line of Kontor
is written in (D-74): no ambient authority, `no_std` engine crates, justified
`unsafe` only, vetted dependencies, and strongly intentional code. "Defended
Rust" in any Kontor document, review, or discussion means everything in this
document.

## 1. Principle (D-66)

**Code can only do what it was explicitly given the authority to do.**

The protocol is already capability-based: keys, grants, and delegation
certificates are explicit, unforgeable authority. The code follows the same
rule. Authority is visible in function signatures, flows only by being
passed, and can be narrowed (attenuated) but never widened or conjured.

Concretely, no Kontor code outside the composition root may:

- touch the filesystem, network, environment variables, processes, or
  signals directly;
- read a clock or a random-number source directly;
- spawn threads or tasks directly;
- use global or thread-local mutable state (`static` with interior
  mutability, `lazy_static`, global `OnceLock`, `thread_local!`);
- log through a global logger or subscriber.

Every such effect comes from a **capability object** passed in explicitly.

### 1.1 Accepted exceptions

These are global by nature in Rust and are the **only** exceptions:

| Exception | Mitigation |
|-----------|------------|
| Global memory allocator | Data-sized allocations use fallible APIs (`try_reserve`) against an explicit `MemoryBudget` capability |
| Stack | No unbounded recursion in core crates (enforced by review and lint where possible) |
| CPU time | Bounded by the executor's scheduling and by fuel for extensions (D-34) |

Any new exception requires a recorded decision. Recorded so far:

- D-100: the host-side FIPS provider (`aws-lc-rs`) uses `std`, FFI, and its
  own validated DRBG. It lives only in host crates.

## 2. Structure and enforcement (D-67)

```
kontor-caps        (no_std)  capability trait definitions only
kontor-core-*      (no_std + alloc)  page format, crypto suites, storage,
                             transactions, IR, planner, executor, MLS
                             integration, consensus
kontor-host-std    (std)     OS implementations of capabilities; the
                             composition root (main) for servers/desktop
kontor-host-wasm   (std/web) browser implementations
kontor-host-mobile (std)     iOS/Android implementations
kontor-sim         (std)     deterministic implementations for DST (D-36)
```

- **Engine crates are `#![no_std]` with `alloc`.** They *cannot* call the OS,
  because `std` is not linked. This is enforcement by construction, not by
  convention, and it also serves portability (D-62).
- **Only host crates link `std`.** Each host crate is a thin layer that
  implements the capability traits and constructs capabilities at the
  composition root. They are guarded by Clippy `disallowed-methods` and
  `disallowed-types` (for example `std::time::Instant::now`,
  `SystemTime::now`, `std::thread::spawn`, `std::env::*`, `std::process::*`)
  everywhere except the specific modules that implement the capabilities.
- **Hash maps.** `std`'s default `RandomState` draws ambient randomness and
  is nondeterministic. Core crates use `BTreeMap`, or hash maps with an
  explicit keyed hasher seeded from the `Entropy` capability.

### 2.1 Capability sketch

Illustrative, not final API:

```rust
// kontor-caps (no_std)
pub trait MonotonicClock { fn now(&self) -> MonoInstant; }
pub trait WallClock      { fn now(&self) -> Result<UnixTime, ClockError>; }  // see 11 §2.1
pub trait Entropy        { fn fill(&mut self, buf: &mut [u8]) -> Result<(), EntropyError>; }
pub trait BlockStore     { /* read/write/sync of fixed-size pages, D-51 */ }
pub trait PeerLink       { /* send/recv to ONE authenticated peer */ }
pub trait Spawner        { /* spawn onto the deterministic executor, D-38 */ }
pub trait Telemetry      { /* structured events; see §6 */ }

// Attenuation: authority can be narrowed, never widened.
impl Dir {
    pub fn subdir(&self, name: &PathSegment) -> Result<Dir, IoError>;
    pub fn read_only(&self) -> ReadOnlyDir;
}
```

A storage node's composition root is the only place where a real `Dir`,
real sockets, and the real clock come into existence. In simulation,
`kontor-sim` passes deterministic implementations of the same traits, so the
simulated program *is* the production program (D-38).

## 3. Unsafe code (D-68)

- `unsafe` is **forbidden by default** across the workspace.
- It is allowed only with **explicit justification**:
  - a recorded entry in `UNSAFE.md` naming the crate, module, reason, and
    the invariants relied upon;
  - a `// SAFETY:` comment on every unsafe block
    (`clippy::undocumented_unsafe_blocks` denied);
  - Miri coverage of the module, and fuzzing where it parses input.
- CI fails if `allow(unsafe_code)` appears anywhere not listed in
  `UNSAFE.md`.
- Expected users: cryptographic primitive bindings, the allocator interface,
  and FFI in host and binding crates (D-20).

## 4. Dependencies (D-69)

- Dependencies are audited with `cargo-vet`, including a Kontor-specific
  **"no ambient authority"** criterion: the crate performs no I/O, spawns no
  threads, reads no clocks, randomness, or environment, and keeps no global
  mutable state, unless that is its declared purpose.
- **Vetted exceptions are allowed**: a dependency that uses `std` or ambient
  authority may be used in host crates, wrapped behind a capability
  interface, after audit. Core crates are `no_std` and so can only take
  `no_std` dependencies.
- **Build scripts and proc-macros** run with ambient authority at build time.
  They are vetted the same way, and builds run sandboxed to support
  reproducibility (06 §6).

## 5. Strongly intentional code

### 5.1 No hidden panics (D-70)

- Denied in core crates: `unwrap`, `expect`, `panic!`, `todo!`,
  `unimplemented!`, `unreachable!`, unchecked indexing and slicing,
  unchecked arithmetic (`clippy::arithmetic_side_effects`), and lossy `as`
  casts.
- Every failure is an explicit, typed error.
- Release builds use `panic = "abort"`, so a bug cannot unwind into a
  half-updated state.

### 5.2 No implicit conversions (D-71)

- Newtypes for every identifier, version, epoch, size, and unit
  (`DomainId`, `Epoch`, `PageNo`, `CommitVersion`, `Bytes`).
- No `From`/`Into`, `Deref`, or `AsRef` on security-sensitive types.
  Conversions are named functions that state their intent
  (`Epoch::next()`, `PageNo::checked_add()`).

### 5.3 Typestate protocols (D-72)

Protocol states are types, so invalid sequences do not compile:

```rust
let txn: Txn<Draft>     = session.begin(snapshot);
let txn: Txn<Executed>  = txn.execute(plan, &keys)?;
let txn: Txn<Signed>    = txn.sign(&signer)?;      // only Signed can be submitted
let receipt             = ordering.submit(txn)?;    // takes Txn<Signed> by value
```

The same pattern applies to key lifecycle (`EpochKey<Active>` →
`EpochKey<Retired>` → destroyed), delegation, recovery, and page
verification (`RawPage` → `Page<Verified>` → `Page<Opened>` →
`Entry<Verified>`, see [14](14-entry-encryption-and-provenance.md) §9; only
verified pages can be opened).

### 5.4 Secrets

- Secret key types do not implement `Clone`, `Copy`, `Debug`, `Display`, or
  `Serialize`. They are zeroized on drop and compared in constant time
  (D-43).
- Using a secret requires holding it, so key access is visible in every
  signature that needs it.

## 6. Telemetry (D-73)

- Logging, metrics, and tracing go through a `Telemetry` capability passed
  explicitly. There is no global subscriber.
- Because secret types cannot be formatted (§5.4), they cannot be logged by
  accident.
- Telemetry emitted by client engines is itself domain data: it stays within
  the domain unless the domain grants it elsewhere.

## 7. Lint baseline

A workspace-level lint configuration, `[workspace.lints]` in `Cargo.toml`
plus `clippy.toml`, is created in M0 and is part of the M0 exit criteria
(see [07](07-phasing-and-milestones.md)). It includes at least:

```toml
[workspace.lints.rust]
unsafe_code = "deny"            # exceptions listed in UNSAFE.md, checked by CI

[workspace.lints.clippy]
unwrap_used = "deny"
expect_used = "deny"
panic = "deny"
todo = "deny"
unimplemented = "deny"
unreachable = "deny"
indexing_slicing = "deny"
arithmetic_side_effects = "deny"
as_conversions = "deny"
undocumented_unsafe_blocks = "deny"
dbg_macro = "deny"
print_stdout = "deny"
print_stderr = "deny"
exit = "deny"
mem_forget = "deny"
std_instead_of_core = "deny"
std_instead_of_alloc = "deny"
```

## 8. Additional enforcement

- **Custom statics lint (D-75).** A custom lint (via `dylint`) rejects
  `static` items with interior mutability and `thread_local!` in every
  crate, host crates included, closing the gap Clippy leaves. It runs in CI.
- **Test code (D-76).** `unwrap`, `expect`, and `panic!` are allowed in
  `#[cfg(test)]` code and test-only crates, where a panic is a test failure.
  Every other Defended Rust rule, including no ambient authority, still
  applies in tests.

## 9. Open questions

None outstanding.
