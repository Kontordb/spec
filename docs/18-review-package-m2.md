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
- Tentative writes in a browser live in its page store: how long each
  browser keeps them, and what eviction does, is not yet characterized
  (an M2 exit criterion).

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
principal, within the keyspaces granted, and nest at most 8 deep.

Open points:

- `wasmi` is the only interpreter, and the reviewers should treat its
  isolation as part of what they review. On Windows a test of `kontor-ext`
  crashes in debug builds (an access violation) and is under
  investigation.
- A trigger that runs statements acts as the principal who wrote the row:
  an approved extension can do, within its grants, what that principal
  could. Approval is the only gate on what an extension decides to do.
- The transactions a trigger writes do not yet record which extension
  wrote them.

## 6. The browser

A device in a browser is the program's device on another host: the same
engine, compiled to WebAssembly (`kontor-web`).

- **Keys at rest** (P-66): each secret is sealed with ChaCha20-Poly1305
  under a key HKDF-SHA256 derives from the passkey's 32-byte PRF output at
  the fixed salt `kontor-web device keys v1`, with the secret's name as
  associated data. The passkey stays in the authenticator; the PRF output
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
- How long each browser keeps IndexedDB and OPFS data, and what it evicts
  when, is not yet characterized; `persist()` asks for persistent storage
  and reports whether the browser granted it.
- The passkey helper has not been run against a real authenticator; the
  WebAuthn flows are tested in CI only as far as a headless browser goes.

## 7. Anchoring

With anchoring on (per domain, off by default), `tend` submits the domain's
signed head to a tiled log, and clients check an RFC 9162 inclusion proof
against a checkpoint signed by the log and cosigned by a quorum of named
witnesses, a consistency proof against the newest checkpoint they kept,
and the anchored head against their own log, so that another history shows
as a fork.

Open point: a node can still show a client a history no witness has seen
until the client next checks the anchor; how often that is depends on how
often it tends.

## 8. The C ABI and the bindings

`kontor-ffi` is the only shipped crate with `unsafe` code (`UNSAFE.md`):
the C ABI in `include/kontor.h`, and the scaffolding UniFFI generates for
Python, Go, Kotlin and Swift. Strings and buffers cross as pointer and
length; nothing is dereferenced without a null check; Miri runs the C
ABI's tests nightly.
Keystores on phones are the platform's: the Android Keystore (AES-GCM under
a key that never leaves it, the secret's name as associated data) and the
Keychain.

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

Open points: the signing key lives in a CI secret, so whoever controls the
repository's secrets can sign; reproducibility is checked across
directories on one runner, not across machines.

## 10. Questions for the reviewers

1. Is deriving window keys from `N_e` with a public window number, and
   handing them out individually, a sound way to scope a delegate, given
   that it also gets every structure key?
2. Is a no-op replacement under the same transaction number the right way
   to make a discard final, or should the node offer an explicit
   cancellation?
3. Is fuel and memory metering in an interpreter enough isolation for
   approved but untrusted code that can run statements?
4. Should the browser's key at rest bind the origin, or the device's
   identity, into the HKDF input as well as the secret's name?
5. Should a release need more than one key?

## 11. Where to look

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
