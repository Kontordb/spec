# 18 — Review Package: what M2 added

Status: **Draft**. Input for a security review of the designs M2 added, as
[16](16-review-package.md) is for keys, recovery and shredding: for now by AI
agents told to attack it (D-243), later by the external audit that 1.0.0
waits for (D-101, D-251). It describes what the code does as of
`1.0.0-rc.1`. Nobody outside the project has reviewed it.

## 1. What to review

| Question | Section |
|----------|---------|
| Can a delegate read or write outside the windows it was given, or after its delegation ends? | §3 |
| Can a device be told a queued write committed, aborted or was discarded when it did not? Can a write be ordered twice, or after it was discarded? | §4 |
| Can an extension reach anything it was not granted, outlive a call, or run without approval? | §5 |
| Can anyone other than the passkey's holder, on the same site, open a browser device's keys? Does the browser's page store attest durability it does not have? | §6 |
| Can a proxy, a node or another site learn or change what a browser and its node say? | §6 |
| Can a node hide a fork from a client that anchors? | §7 |
| Can a caller of the C ABI or a binding make the library misbehave in memory? | §8 |
| Can someone ship a release the project did not build, or one that reads data differently? | §9 |

Out of scope, as in [16](16-review-package.md): the query engine's results
(they are tested against PostgreSQL and SQLite), denial of service, and
traffic analysis. Adversaries are those of 16 §1, plus: a delegate that
keeps every key it was given and uses it as long as it can; a network that
delays, reorders and drops messages; a malicious extension author whose
module an admin approved for one purpose; a malicious web page on another
origin; and the proxy in front of a node.

## 2. Building blocks M2 added

- **Window keys** `N_e,w = KDF(N_e, "kontor/v1/window" || w)`, where `w` is
  the hour of the log time at which the node orders the entry (P-59). The
  window joins each entry's associated data.
- **WebAssembly** through `wasmi` 2.0.5, an interpreter, with fuel and a
  memory limit (P-54).
- **Browser crypto**: the WebAuthn PRF extension (passkeys), HKDF-SHA256
  and ChaCha20-Poly1305 for keys at rest (P-66); the node's TLS in the
  browser through rustls with Kontor's provider (`kontor-tls`, P-57).
- **Anchoring**: C2SP tlog-tiles, RFC 6962 trees, the C2SP witness
  protocol.
- **Releases**: minisign over `SHA256SUMS`; CycloneDX SBOMs.

## 3. Delegation

A delegation is a control entry an admin signs: delegate, partition, first
and last window, whether it may write, the hash of the sealed keys, and
optionally the hash of an attested enclave measurement. It reaches at most 31
days past its entry's log time. The keys go to the delegate under ML-KEM:
the partition's blinding key, the structure key of every epoch, and `N_e,w`
for each (epoch, window) in range that has entries, plus the rest of the
current epoch's windows in range. Never `N_e` itself, so the delegate
derives nothing outside its windows; merged counters and subject rows stay
under keys it never gets.

The node admits a delegate's transaction only if the delegate submits it
itself, its delegation allows writes, and covers the window the node is
ordering in. Every client that verifies the log checks the same.

A delegation ends when an admin ends it, revokes the delegate, or replaces
it with one that drops windows from now on; in each case the client starts
a new epoch of the partition first, so that keys the delegate holds open
nothing ordered afterwards. Otherwise it ends at the next epoch rotation
(daily, D-44), as the delegate gets no keys of later epochs.

Tested: `tla/Delegation.tla` (§3 invariants `Scope`, `ReadScope`,
`NoReadAfterEnd`; windows by a writer's clock, and an end without a new
epoch, each fail); seeded runs whose traces replay against it; and
`a_delegate_reads_only_its_windows`,
`a_revoked_delegate_reads_nothing_written_after`. The model found that
revoking and narrowing did not rotate, and they now do.

Open points:

- Between an admin's decision and the rotation's control entry, entries
  can still be ordered; the client rotates before it signs the end, so
  what is ordered meanwhile is sealed in the new epoch. An admin client
  that does not (an older one, or one whose rotation fails) leaves the
  delegate reading until the next daily rotation.
- A delegate sees the blinded write sets of transactions it cannot open,
  and every structure key: the shape of the partition's trees over all of
  history (D-177).

## 4. Offline writes

A device queues a write while its node cannot be reached: prepared, signed
against the version it last saw, and kept durably with its transaction
number (author, sequence number). Sent later, the node orders it only if the
number is new and nothing it read changed since; otherwise it answers
duplicate or conflict. Requests may arrive after the device gave up on them,
and answers may be lost.

The device records durably that a write was sent before sending it. On a
duplicate it follows the log and looks for the number: its own statement
there means committed; another means the replacement a discard ordered.
Discarding a write that was sent orders first, under the same number, a
transaction that deletes a row no one has (`\xffkontor/void/` and 16
random bytes); the original can never be ordered after it, and if it
already was, the device reports it committed. Writes queued longer than 7
days are not sent on their own (D-56).

Tested: `tla/OfflineSubmission.tla` (`Once`, `CommittedTrue`, `RefusedTrue`,
`NoLoss`, `Serializable`; four rejected rules each fail); seeded runs over a
wire that holds requests and loses answers, whose traces replay against it
and which compare each report with the log. The model found two faults
(a duplicate reported aborted without following the log; a discard that
dropped a write the node had ordered or could still order), both fixed.

Open points:

- The replacement row is a real row under a reserved prefix: an
  application that writes keys starting `\xffkontor/void/` could collide,
  at odds of 2^-128 per replacement.
- Queued writes are sealed on the device, each under a key of its own in
  the device's key tree, dropped once the write is settled. A device whose
  storage is rolled back (a profile or a disk restored) gets back the keys
  and writes it held then; nothing on the device detects that.

## 5. Extensions

An extension is a WebAssembly module in the catalog with its author's
verifying key, the author's signature, and its grants (`read`, `write`,
`net`), at most 4 MiB. It runs only once approved in the control log by as
many admins as re-certification needs (P-61), and only while its signature
checks. Each call gets a fresh instance, 100 million units of fuel and
16 MiB of memory; nothing outlives a call; there is no clock or randomness,
and NaNs are canonical, so every client computes the same. A module may
import only `kontor.run`, `kontor.take` and, with `net`, `kontor.fetch`.
Functions only compute. Triggers may run statements as the writing
principal, within the keyspaces granted, and nest at most 8 deep; the
triggers one statement fires may ask the host at most 10,000 times. A
trigger's extension must be of its table's keyspace, and an extension once
dropped cannot be created again as it was. Every limit fails the call alike
on every client: memory grown past the limit traps rather than giving the
module -1, and modules are translated before any call, so no call's fuel
depends on earlier ones.

Open points:

- `wasmi` is the only interpreter, and the reviewers should treat its
  isolation as part of what they review. On Windows, the tests of
  `kontor-ext` that call the host (suspending a call, or refusing a
  request) end in an access violation in debug builds, with a 64 MiB
  stack too; in release builds all ten pass, with debug assertions and
  overflow checks turned on as well, so the crash comes with the
  optimization level, and CI tests Windows in release. Linux, macOS and Linux ARM64 pass in debug. The crate has no
  unsafe code, so the fault is in `wasmi` or below it, and its cause is
  not yet known: an access violation that optimization hides may be
  undefined behaviour, which the reviewers should look for there.
- A trigger that runs statements acts as the principal who wrote the row:
  an approved extension can do, within its grants, what that principal
  could. Approval is the only gate on what an extension decides to do.
- Triggers run in the writer's client, so they are no access control: a
  member can write with a client that runs none. A withdrawal takes
  effect when the client next reads the control log, not inside an open
  transaction or while it is offline.
- The transactions a trigger writes do not yet record which extension
  wrote them.

## 6. The browser

A device in a browser is the program's device on another host: the same
engine, compiled to WebAssembly (`kontor-web`).

- **Keys at rest** (P-66): each secret is sealed with ChaCha20-Poly1305
  under a key HKDF-SHA256 derives from the passkey's 32-byte PRF output at
  the fixed salt `kontor-web device keys v1`, with the device's name and
  the secret's name as associated data. The passkey stays in the authenticator; the PRF output
  is held in the page's memory while the device is open. Without PRF,
  keys stay in memory for the session.
- **Pages** (P-67): appended pages stay in memory until a sync writes them
  all, in one IndexedDB transaction with strict durability that must
  commit, or to an OPFS file through a synchronous access handle in a
  worker, flushed. Only then does the sync attest durability.
- **The node** (P-68): the browser opens a WebSocket (`wss://`, through a
  proxy that adds the browser's TLS) and speaks the node's own TLS 1.3
  inside it, X25519MLKEM768 only, with raw Ed25519 keys pinned on both
  sides: the proxy sees ciphertext. The protocol is named by ALPN
  (`kontor/1`).
- **Witnesses and logs** answer any origin (CORS): what they serve is public
  and signed, and requests carry no credentials.

Open points:

- Script on the device's own origin can call the page's API, and can ask
  the authenticator for the PRF output as the page does (user presence
  permitting): the origin is the boundary, as for any web application.
- How long each browser keeps IndexedDB and OPFS data is characterized
  from the browsers' documentation (doc 17 §9.14): Safari deletes a site's
  storage after seven days without a visit even when persistence was
  granted. `persist()` asks for persistent storage and reports whether the
  browser granted it.
- The passkey helper has not been run against a real authenticator; the
  WebAuthn flows are tested in CI only as far as a headless browser goes.

## 7. Anchoring

With anchoring on (per domain, off by default), `tend` submits the domain's
signed head to a tiled log, and clients check an RFC 9162 inclusion proof
against a checkpoint signed by the log and cosigned by a quorum of named
witnesses, a consistency proof against the newest checkpoint they kept,
and the anchored head against their own log, so that another history shows
as a fork.

Each check compares every head of the domain that the log took since the
device's last check, whichever device anchored it, so a node that shows two
devices two histories is caught once both have anchored. `--anchor` needs a
witness to cosign the log; a witness named twice counts once.

Open points: a node can still show a client a history no witness has seen
until the client next checks the anchor; how often that is depends on how
often it tends. With a quorum smaller than the witnesses named, two trees
can each gather one if `2 × quorum − witnesses` witnesses cosign both. The
log takes entries from anyone (`POST /add`); it cannot forge one, but it
relies on the network for limits.

## 8. The C ABI and the bindings

`kontor-ffi` is the only shipped crate with `unsafe` code (`UNSAFE.md`):
the C ABI in `include/kontor.h`, and the scaffolding UniFFI generates for
Python, Go, Kotlin and Swift. Strings and buffers cross as pointer and
length; nothing is dereferenced without a null check; Miri runs the C
ABI's tests nightly.
Keystores on phones are the platform's: the Android Keystore (AES-GCM under
a key that never leaves it, the secret's name as associated data) and the
Keychain.

Closing a domain waits until it is closed and its last check with the
witness is done; while one is open, its engine holds a lock on the
device's directory. A keystore callback that fails gives an error, not an
abort.

Open points: a caller who frees a handle twice, or uses one after freeing
it, is outside what the library can check in C; and UniFFI's generated
code is other people's unsafe code, reviewed by no one here.

## 9. Releases and compatibility

Releases are built in CI with paths mapped and `SOURCE_DATE_EPOCH` set; a
second build in another directory must give the same bytes. Each carries
SBOMs, `SHA256SUMS`, and a minisign signature of the sums under the
project's key, whose public half is `release/minisign.pub` in the
repository. Golden files written by `1.0.0-rc.1` (a node's, a witness's and
a device's directories, a recorded wire session, IR statements) must be
read the same by every later build.

Only a tag whose commit is on `master` is released. The signing key is a
secret of a `release` environment with a required reviewer, which only the
publishing job sees; that job runs no code from crates, and actions are
pinned by commit. The reproducibility check compares the archive that is
shipped. The signature's trusted comment names the version.

Open points: the key has no password, as CI signs unattended, so whoever
controls the environment's secrets can sign; reproducibility is checked
across directories on one runner, not across machines.

## 10. The red-team round

Before `1.0.0-rc.1`, AI agents told to break M2 (D-243) reported about 30
findings. Each was first shown by a test that failed, then fixed, and the
fix checked by breaking it again and seeing the test fail; one was
confirmed by reading only, as 64-bit hosts allocate lazily. Among them:
delegated statements whose values could be changed or replayed (A1);
a node that could steer a writer's window through its clock (D1); queued
writes kept in plaintext on the device (D5); a URL that passed an
extension's host grant (X1); extension results that differed between
clients (X5); approval not bound to the keyspace an extension is used in
(X4); anchors of other devices not compared (A2); release jobs that could
write or see the key without need (A5–A7); and browser secrets saved after
the pages that needed them (B1).

Accepted and documented: services anyone may reach rely on the network for
rate limits (an anchor log's `POST /add`, a node's WebSocket slots behind a
proxy); a node can make a browser hold 256 MiB for one message; rollback
of a device's own storage is not detected on it; triggers are no access
control. Refuted as a silent attack: a node that orders a commit after the
rotation it predates is refused by everyone who follows the log.

## 11. Questions for the reviewers

1. Is deriving window keys from `N_e` with a public window number, and
   handing them out individually, a sound way to scope a delegate, given
   that it also gets every structure key?
2. Is a no-op replacement under the same transaction number the right way
   to make a discard final, or should the node offer an explicit
   cancellation?
3. Is fuel and memory metering in an interpreter enough isolation for
   approved but untrusted code that can run statements?
4. The browser's key at rest binds the device's name and the secret's name
   as associated data. Should it bind the origin too, or keep a counter
   against rollback?
5. Should a release need more than one key?

## 12. Where to look

| Subject | Code (`Kontordb/kontor`, `crates/`) | Tests |
|---------|------|-------|
| Delegation | `kontor-client/src/delegation.rs`, `kontor-log/src/control.rs`, `state.rs` | `kontor-kv/tests/messages.rs`, `messages/delegates.rs`, `tla/Delegation.tla` |
| Offline writes | `kontor-client/src/offline.rs` | `kontor-kv/tests/kv.rs`, `messages.rs`, `messages/offline.rs`, `tla/OfflineSubmission.tla` |
| Extensions | `kontor-ext`, `kontor-client/src/extension.rs` | `kontor-kv/tests/extensions.rs` |
| Browser | `kontor-web`, `kontor-tls`, `bindings/web/passkey.js` | `kontor-web/src/tests.rs` (in CI, headless Chrome), `kontor-tls/src/tests.rs` |
| WebSocket and ALPN | `kontor-host-std/src/tls.rs`, `kontor-server` | `kontor-host-std` tests, `kontor-tls/src/tests.rs` |
| Anchoring | `kontor-witness`, `kontor-server` (`--anchor`) | `kontor-witness` tests |
| C ABI and bindings | `kontor-ffi`, `bindings/` | Miri nightly, the `bindings` CI job |
| Releases | `.github/workflows/release.yml`, `release/` | the `reproducible` job; golden tests in `kontor-server`, `kontor-kv`, `kontor-sql` |
