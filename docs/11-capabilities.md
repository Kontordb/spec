# 11 — Capability Traits (`kontor-caps`)

Status: **Draft**. Style decided (D-109 to D-114). Implements Defended Rust
([08](08-defended-rust.md), D-66). The API below is a sketch; names and
signatures will change during M0.

## 1. Rules

- **Async methods in traits (D-109).** I/O capabilities use plain `async fn`
  in traits (stable Rust, `no_std`), run on the deterministic executor
  (D-38). The simulator controls every await point.
- **Narrow, per capability (D-110).** Each component takes exactly the
  capabilities it needs, as separate parameters. There is no `Env` or
  context bag, which would itself become ambient authority.
- **Generics (D-111).** Capabilities are generic parameters, so the full
  authority of every component is visible in its type and costs nothing at
  runtime.
- **Revocable where handed outward (D-112).** Capabilities given to
  extensions, delegates, or client sessions are wrapped so the giver can
  revoke them. Core internal capabilities are plain.
- **Duplication is explicit (D-113).** Capabilities do not implement
  `Clone`. Where sharing authority is allowed, a named `share()` method does
  it, so every duplication is a visible, reviewable act.

```rust
// Authority is visible in the type.
pub struct Pager<B: BlockStore, C: MonotonicClock, M: MemoryBudget> { /* ... */ }

impl<B: BlockStore, C: MonotonicClock, M: MemoryBudget> Pager<B, C, M> {
    pub fn new(store: B, clock: C, memory: M) -> Self { /* ... */ }
}
```

## 2. Traits

### 2.1 Time

```rust
pub trait MonotonicClock {
    fn now(&self) -> MonoInstant;
    async fn sleep_until(&self, deadline: MonoInstant);
}

/// Wall-clock time is untrusted: used for display and audit timestamps,
/// never for ordering or security decisions.
pub trait WallClock {
    fn now(&self) -> Result<UnixTime, ClockError>;
}
```

```rust
/// Trusted time: log time from the control log (D-131), monotonic and
/// robust to f lying replicas. The only time used for expiries,
/// windows, and rotations (D-155).
pub trait TrustedTime {
    fn log_time(&self) -> LogTime;
}
```

### 2.2 Randomness

```rust
pub trait Entropy {
    fn fill(&mut self, buf: &mut [u8]) -> Result<(), EntropyError>;
}
```

The host seeds a CSPRNG from the OS once, at the composition root. In
simulation it is seeded from the run's seed. All key generation, salts, and
ML-DSA hedging draw from here (D-99).

### 2.3 Storage

```rust
pub trait BlockStore {
    async fn read(&self, at: SegmentPos, buf: &mut PageBuf) -> Result<(), IoError>;
    async fn append(&self, page: &PageBuf) -> Result<SegmentPos, IoError>;
    /// Durability barrier. The returned token is required to acknowledge
    /// a commit, so "acked before durable" cannot compile (D-4, D-72).
    async fn sync(&self) -> Result<Synced, IoError>;
}
```

Attenuations: `ReadOnly<B>`, and `B::scoped(keyspace_id)`, which can only
touch one keyspace's segments.

```rust
pub trait SecretStore {
    fn load(&mut self) -> Result<Vec<u8>, IoError>;
    fn replace(&mut self, secrets: &[u8]) -> Result<(), IoError>;
}
```

Keeps a device's root keys between runs (D-118), in a keychain, a secure
element or a private file. Only clients get one.

### 2.4 Network

```rust
/// A connection to ONE authenticated peer.
pub trait PeerLink {
    fn peer(&self) -> &PeerIdentity;
    async fn send(&self, msg: &Frame) -> Result<(), NetError>;
    async fn recv(&self) -> Result<Frame, NetError>;
}

pub trait Dialer {
    type Link: PeerLink;
    async fn dial(&self, peer: &PeerIdentity) -> Result<Self::Link, NetError>;
}

pub trait Listener {
    type Link: PeerLink;
    async fn accept(&self) -> Result<Self::Link, NetError>;
}
```

Attenuation: `Dialer::restrict(allowed_peers)`. A component given a
restricted dialer cannot reach any other peer.

### 2.5 Tasks and memory

```rust
pub trait Spawner {
    fn spawn<F: Future<Output = ()> + 'static>(&self, task: F) -> TaskHandle;
}

pub trait MemoryBudget {
    /// Released when the reservation is dropped.
    fn try_reserve(&self, bytes: Bytes) -> Result<Reservation, OutOfBudget>;
}
```

`MemoryBudget` is the mitigation for the global-allocator exception
(08 §1.1): data-sized allocations reserve first.

### 2.6 Telemetry

```rust
pub trait Telemetry {
    fn emit(&self, event: &Event);
}
```

`Event` is structured, with typed fields. Secret types cannot be formatted
(08 §5.4), so they cannot become event fields (D-73).

## 3. Revocation (D-112)

```rust
let (session_store, revoker) = revocable(store.scoped(keyspace));
spawner.spawn(run_session(session_store /* , ... */));
// later
revoker.revoke();   // every further call returns Err(Revoked)
```

Used for: WASM extensions (D-35), delegates (D-7), client sessions, and
anything else that receives authority it might later lose.

## 4. Implementations

| Crate | Implements |
|-------|------------|
| `kontor-host-std` | OS files, sockets, clocks, OS-seeded CSPRNG |
| `kontor-host-wasm` | OPFS/IndexedDB (D-88), browser networking |
| `kontor-host-mobile` | iOS/Android storage and networking |
| `kontor-sim` | Deterministic, fault-injecting versions of every trait (D-36) |

## 5. Threading model (D-114)

**Thread-per-core.** Each core runs its own single-threaded deterministic
executor, and work is sharded across cores rather than shared. There are no
locks on the data path and no `Send` bounds on futures, and production
scheduling matches simulation closely. Cross-core communication is by
explicit message passing, itself a capability.

## 6. Open questions

None outstanding.
