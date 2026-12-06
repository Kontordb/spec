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
| `kontor-domain` | `no_std` | Domains, nesting, floors, membership, recovery policies; now part of `kontor-log` (§9.7) | D-21–D-27, D-48, D-228 |
| `kontor-mls` | `std` | Group key management: OpenMLS behind a narrow trait, so the implementation can be replaced | D-24, D-44, D-198 |
| `kontor-ir` | `no_std` | The public query IR (draft) and its encoding | D-60, D-84–D-87 |
| `kontor-sql` | `no_std` | Key-value and core relational SQL front-end to the IR, with Kontor's own parser | D-59, D-199 |

`kontor-sim` gains a simulated network (drops, delays, reordering,
duplication, partitions) and an adversarial storage node; `kontor-host-std`
gains the `Dialer`/`Listener` capabilities ([11](11-capabilities.md) §2.4)
over TLS 1.3 with a hybrid post-quantum key exchange (D-197). `kontor-kv` stays as the single-process
composition of client and node, for tests and benchmarks.

## 3. CI additions

1. macOS joins the test matrix (M1 platform).
2. The simulation smoke run and the nightly run cover the networked
   composition as well as the single-process one, with the seed targets
   of D-227.
3. The Byzantine scenarios of §5 run on every PR (they are deterministic
   tests, not random seeds).
4. Fuzzing covers `kontor-wire` and `kontor-ir` decoders.
5. Nightly TLA+ adds the client–node model of W9.

## 4. Workstreams

Ordered by dependency. Each item ends in one or more reviewable PRs.

| # | Workstream | Delivers | Depends on |
|---|-----------|----------|------------|
| W1 | Role split | `kontor-node` and `kontor-client` extracted from `kontor-kv`, talking through an in-process channel; `kontor-kv` becomes their composition; every M0 test and simulation seed still passes | — |
| W2 | Wire and network | `kontor-wire`; simulated network in `kontor-sim`; `kontor-host-std` transport (D-197); client and node in separate processes | W1 |
| W3 | Freshness and forks | Client-side defences of [03](03-storage-integrity-and-resilience.md) §2.1–§2.2: per-client highest version and regression rejection, checkpoints at enrollment and recovery, witness co-signing (C2SP protocol, D-54, D-125), signed-root gossip between clients | W2 |
| W4 | Domains | Domain primitive with nesting, parent access only by the child's grant, floors and their acceptance (D-21–D-23, D-48); the control log becomes the domain's | W1 |
| W5 | Group keys | MLS (D-24) through OpenMLS behind `kontor-mls` (D-198); epoch rotation daily and on membership change, delegation keys per epoch (hourly ones deferred, D-177); `SEALED BY` partitions (D-46) | W4 |
| W6 | Recovery | Per-kind defaults (D-25), no data until a verified recovery path exists (D-26), liveness checks (D-27), new shares whenever trustees change (D-228) | W4, W5 |
| W7 | Audit | Audit log of every operation including reads, encrypted to the domain (D-15); external anchoring (D-16) is left to M2: M1 gives the signed log head to publish (§9.10) | W2, W4 |
| W8 | Query | Public IR draft (D-60) and `kontor-sql`, with its own parser (D-199), for key-value and core relational SQL (D-59, partial); policy enforcement where [05](05-query-and-ir.md) §3 places it | W1 |
| W9 | Specifications | TLA+ model of client, node and witness: a Byzantine node may forge, withhold, replay, fork or roll back; honest clients detect each. Trace validation from the networked simulation | W2 (traces), otherwise parallel |
| W10 | Review package | Write-ups of the key hierarchy, recovery and shredding designs for reviewers: agent reviews now, an external review later (D-243) | W5, W6 |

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
- The networked composition passes the D-227 seed targets, with network
  faults added to disk faults.
- The client–node TLA+ model checks, and networked simulation traces
  validate against it.
- macOS runs the full test suite in CI.
- No external review at M1 (D-243, which dropped this criterion): agent
  reviews stand in until there is one, and the W10 package is ready for it
  (§9.16).

## 6. Alongside W1

M1 starts with W1, which changes no spec decision and adds no dependency
(D-200). Alongside it:

- The M0 proposals D-201 to D-227 are confirmed (now D-201 to D-227).
- The `cargo-vet` exemptions left from M0 are audited or justified before
  W2 adds the network, MLS and transport dependencies. *As built:* they were
  not. They stay recorded exemptions, each listing the criteria it lacks,
  and agents reviewed the riskiest crates instead (§9.16). Auditing the
  backlog remains due before the external audit that ends M2.

## 7. Risks

| Risk | Mitigation |
|------|------------|
| The role split changes every engine path at once | W1 keeps an in-process channel and the existing simulation; nothing moves over a network until every M0 seed passes on the split |
| OpenMLS is large, `std`-only and heavy on dependencies | Keep it behind `kontor-mls` with a narrow trait, in the host layer; audit its dependencies in `cargo-vet` before W5 lands |
| Witness and gossip designs add moving parts to a single-node preview | W9 models them before W3 lands; witnesses use an existing protocol (C2SP) |
| Query work grows into M2's multi-model scope | M1 takes key-value and core relational SQL only; JSON, graph, time series and vectors stay in M2 |
| Scope creep into M3 (cluster) | M1 has one storage node; replication across nodes waits for M3 |

## 8. Open questions

None outstanding.

Settled: transport (D-197), MLS implementation (D-198), SQL parser (D-199),
recovery shares (D-228).

## 9. W1 design: the role split

### 9.1 Which state goes where

**Storage node** (holds no keys; checks only what it can without them):

- The mirrors: frames, pages, scrubbing, crash recovery and its void
  markers (doc 03 §4, D-223, D-224).
- The control log, verified: principals and their public keys and roles,
  partitions, epochs, heartbeats and log time (D-150, D-173).
- Per partition: the hash-chained log (links and signed manifests), used
  `(author, seq)` pairs, the resolver over blinded read and write sets with
  leaf lineage (D-156, D-175), accepted roots with their rebuild manifests
  (the cross-check of D-116 compares two signed roots, which needs no
  keys), shred records and their completion entries, and rebuild progress.
- The ordering checks before an append, as `check_tx` does today: page
  hashes against the manifest, signatures, epoch, roles, conflicts
  (D-185, D-191).

**Client**:

- Key custody and the key tree (D-163), entropy, sequence numbers, the
  offline queue (D-170).
- Everything that needs keys: encryption, decryption, write sets, rebuilds
  and the verdicts they record, re-keying, shred completion.
- A verified replica of what it reads from the node: the log chain up to
  the head it has seen, accepted roots, the control log. It never trusts
  the node's copy; it verifies what it fetches, as recovery does today.
- Caches: opened tree pages, verified transactions and statements, verdicts.
- Its own local storage for the key tree and its checkpoint. Today the
  key-tree frames share the mirrors with the log; a storage node must
  never hold them, even encrypted under custody, because it would then
  hold everything an offline attack on the custody root needs.

### 9.2 The node's API

Requests a client sends, each answered with data the client verifies:

| Request | Answer | The client verifies |
|---------|--------|---------------------|
| `Order(built transaction)` | acknowledgement: position, chain head | the chain head against its replica |
| `AppendControl(signed entry)` | control position | the control chain |
| `Log(partition, from, to)` | links and signed manifests | the hash chain and every signature |
| `Pages(hashes)` | page bytes | each page's hash; then decryption and the Merkle checks it does today |
| `PublishRebuild(manifest, pages)` | acknowledgement | — |
| `Accepted(partition)` | accepted roots and rebuild manifests | both rebuilders' signatures and equal roots |
| `Control(from)` | control entries | the control chain and admin signatures |
| `Head(partition)` | head position, chain head, control head | against its replica (freshness and witnesses come with W3) |

Re-keying (doc 14 §7) and shred completion add requests of the same
shape: the client computes, signs and submits; the node checks what it
can and orders.

### 9.3 Stages

Each stage is one or more PRs, and every M0 test, regression seed, the
D-227 seed targets and trace validation pass after each.

1. **State.** Inside `kontor-kv`, the engine's state is grouped into a
   `Node` and a `Client` value, and the engine holds one of each. No
   behaviour changes.
2. **API.** Every interaction from client to node goes through the
   requests of §9.2, as calls on an in-process node. The client stops
   reading node state directly.
3. **Client storage.** The key tree and the client's checkpoint move to the
   client's own `BlockStore`, which the simulator also faults.
4. **Crates.** `kontor-node` and `kontor-client` are extracted;
   `kontor-kv` composes them. Requests and answers are encoded as
   messages, so W2 can put the simulated network between them.

### 9.4 Result

All four stages are done.

| Crate | Holds |
|-------|-------|
| `kontor-log` | What both sides share, without keys: log state, frames, mirrored storage and verification |
| `kontor-wire` | The messages, and both ends of the exchange |
| `kontor-node` | The storage node |
| `kontor-client` | The client, against any implementation of the node interface |
| `kontor-kv` | Both in one process, with the M0 engine's API |

In one process the node hands each appended entry to the client, already
checked. Over messages it only acknowledges. The client then reads the log
from where it left off, verifies every frame, and confirms that what it sent
is there. That replaces the separate `Log`, `Accepted`, `Control` and `Head`
requests of §9.2.

For W2, still open:

- **Reading the log from the start** costs a signature check per
  transaction. Clients need to resume from stored state.

### 9.5 W2: wire and network

| Crate | Adds |
|-------|------|
| `kontor-caps` | `PeerLink` and `Dialer` ([11](11-capabilities.md) §2.4) |
| `kontor-sim` | A network link that delays messages and breaks |
| `kontor-host-std` | Links over TLS 1.3 (D-197) |
| `kontor-server` | The storage node as a program |

- **Identity.** Each machine has an Ed25519 transport key, shown as a raw
  public key (RFC 7250); there are no certificates. A client accepts only
  the node it dials. A node accepts only the clients it was started with.
  W4 and W5 should move that list into the domain's control log.
- **Lost answers.** When a connection breaks, the client sends the request
  again. It does not trust the answer to the repeat: it reads the log to
  see whether the first one was carried out.
- **Testing.** The fault simulation also runs over a breaking link, with
  disk faults, crashes and re-keys. Randomly damaged messages are tested on
  every run and fuzzed nightly.

### 9.6 W3: freshness and forks

`kontor-witness` implements the C2SP witness protocol. After following the
log, a client signs its head and asks the witness to cosign it (D-231):

| The witness answers | So the node |
|---------------------|-------------|
| with its signature | shows the newest history known |
| that it knows a longer log | withholds commits or rolled back |
| that the histories differ | shows this client a fork |

Clients can also compare signed heads directly. `kontor-server --witness`
runs a witness that keeps its memory across restarts. A test per exit
criterion (§5) covers forging, withholding, replaying, forking and rolling
back.

Not done yet:

- **On by default (D-125).** The `kontor` program asks a witness when it opens
  and when it is done, unless told not to (§9.14). Other programs have to do so
  themselves.
- **Public witnesses.** Done (D-249): `kontor-server --witness --http` takes
  `POST /add-checkpoint` over HTTP, and `kontor --witness <verifier key>@<URL>`
  asks any C2SP witness over HTTP or HTTPS. A public witness cosigns only logs
  it has been told about.

### 9.7 W4: domains

Each domain has its own control log, which now also holds its policy, its
parent's floor and a record of the keys it shared. This is part of
`kontor-log`: a separate `kontor-domain` crate (§2) would only have split
the control log from the state it defines.

- **Floors (D-23, D-48).** The parent signs terms for the child, numbered so
  that they count once. They take effect when an admin of the child accepts
  them, and only if the child's policy meets them already (D-232).
- **Parent access (D-22).** A parent has no special access. Like any other
  domain, it reads a partition after an admin shares that partition's keys
  with it (D-233). It sees what the keys open now: later epochs and data
  subjects need another share.
- **Not enforced yet.** A policy says whether recovery, escrow and audit are
  required, and how long history is kept. W6 acts on recovery and escrow.
  §9.15 acts on retention. Auditing is always
  on (D-15), so W7 removed its setting.

### 9.8 W5: group keys

Each device has its own key tree. `kontor-mls` keeps the domain's devices in
one MLS group (D-234). Both the group's changes and new keys go into the
control log, encrypted to the group, so every device sees them in one order
(D-235).

- **Races.** Two devices can make the same key at once. The first in the log
  counts, or the newest if the key is not in use yet. Only the device that
  announced a re-key's keys last can finish that re-key.
- **Removal (D-44).** Removing a member starts a new epoch in every
  partition. `Client::refresh` does the same for epochs older than a day,
  and the program has to call it daily.
- **Bad messages.** Members ignore what they cannot open or verify, and any
  change that brings in someone who is not a principal of the domain. A
  malicious admin can still send a change that only some members can follow;
  those have to join again.
- **Stored secrets.** The group's state is stored encrypted under the key
  tree's root, which rotates each time.

Not done yet:

- **Partitions for some members only.** Every member gets every partition's
  keys. `SEALED BY` with a narrower audience (D-46) needs a group per
  audience, or a child domain. W8 chose the child domain (§9.11).
- **Hourly delegation keys** stay deferred (D-177).

### 9.9 W6: recovery

A **recovery key** wraps every key of the domain. It is split by a rule such
as "any 2 of 3", which can nest, and each share is sealed to its **holder**: a
device, a printed code, a trustee, an escrow party, or the parent domain,
which is for device and site domains that it enrolls (D-25); D-128 rules it
out for any other domain.

- **Where it is.** The shares and wrapped keys are in pages on the storage
  node, not in the log, so they can be erased. Keys made later are in the
  log, sealed to the recovery key.
- **Deletion (D-118).** Completing a shred or a re-key makes a new recovery
  key and erases the old pages. Programs also call `renew_recovery` daily.
- **No data without recovery (D-26).** A new domain refuses partitions until
  enough holders have shown that they can open their shares. An admin can
  choose to do without by setting a policy that does not ask for recovery.
- **Changing the plan (D-128)** takes an admin, the holders it takes to
  recover, and 72 hours. Any admin can cancel it (D-236).
- **Recovering.** Holders check whose device is asking, then approve it. It
  gets the keys, becomes an admin, and rotates every epoch.

Limits, for reviewers:

- The domain needs a group (§9.8), which may have one member.
- After a recovery there is a new group. Devices of the old one that are
  still in use have to apply again.
- A compromised admin device can store a recovery copy that does not work.
  Holders only notice if their own share does not open. Practise a recovery
  from time to time.
- The 72 hours rely on the storage node's clock (D-237). A node that works
  with a thief can skip them.
- Programs have to show plan changes and missing holders to people. Kontor
  records both, but has no way to notify anyone.
- Domains have no recorded kind, so nothing enforces that only a device or
  site domain names its parent as a holder (D-25, D-128). The program that
  makes the plan has to; `kontor` never names a parent.
- No holder's keys rotate yet. D-152 expects only printed codes to stay
  fixed, so its residual risk (holder keys and an archived old slot) applies
  to every holder until a new plan with new holder keys is set ([16](16-review-package.md) §6).

### 9.10 W7: audit

`Client::audit` reads the log again from the start and lists everything that
happened: control entries, transactions and reads. It fails if the node shows
anything other than what the client saw before.

- **Reads (D-15).** The node logs a receipt for every page and log frame it
  serves, in batches (D-238).
- **Passes (D-229).** A member asks for 32 passes, sealed to the domain's
  auditor. An admin with the auditor's key issues all waiting requests at
  once, sorted, so the node cannot tell whose each pass is.
- **Who may connect.** The node serves the devices its operator named, and
  with `--passes`, anyone with a valid pass. This is also how members can be
  admitted without the operator (D-230).
- **Anchoring (D-16)** stays off by default. `Client::gossip` gives the signed
  log head to publish.

Limits:

- A program has to use `Split`, with a separate connection for writes:
  writes are signed, and would show the node who holds the pass.
- If only one member asks for passes before an admin issues them, the node can
  tell whose they are.
- One auditor can trace a pass. A threshold of admins (as D-174 asked for)
  would need the auditor's key to be shared.
- A node can leave out receipts. It cannot change them afterwards.

### 9.11 W8: queries

| Crate | Does |
|-------|------|
| `kontor-ir` | The public query representation (a draft), with one binary form (`ir.cddl`) and a text form |
| `kontor-sql` | Parses SQL into it. What it does not support is refused |
| `kontor-query` | Adds the tables' policies to a query, finds which rows it needs, and runs it on them |
| `kontor-client` | `Database`: tables, transactions, and what rows are encrypted with |

**SQL so far:** `SELECT` with joins, subqueries, grouping, `UNION`, ordering
and limits; `INSERT`, `UPDATE`, `DELETE`; keyspaces, tables with a primary key
and checks, policies, `SEALED BY` and `SEALED BY SUBJECT`. Types are booleans,
64-bit numbers, text, bytes and UUIDs.

**Where rules are enforced** ([05](05-query-and-ir.md) §3):

- *Keys:* each value of the sealed columns has its own partition, made with
  `CREATE PARTITION OF t FOR (...)`. With `IN DOMAIN`, its keys belong to a
  child domain (D-240). Whoever is not a member does not see its rows.
- *Signatures:* an admin signs the tables (D-239).
- *Honest clients:* policies marked `ADVISORY` or `DELEGATED`, primary keys and
  checks. There are no delegates yet, so clients apply both kinds.

Limits:

- A transaction uses one partition (D-241). Tables that are not sealed share
  their keyspace's partition, so this matters for sealed ones.
- A sealed table's primary key is only unique within each partition.
- All rows a query needs are in memory at once. Conditions on the primary key,
  the sealed columns and indexed columns narrow them down.
- **Indexes** (`CREATE INDEX`) are rows in the partition of the rows they are
  for, sealed for the same data subject or retention period. A query reads each
  row an entry leads to and checks it, so a wrong entry costs a read and
  nothing else. A missing one hides its row from queries that use the index.
  Clients keep entries, and one that wrote with the tables as they were before
  the index was made leaves its rows out.
- Not yet: resealing (D-81), mergeable and oblivious
  keyspaces, decimals, times, recursive queries, window functions, and signed
  queries for delegates (D-86).

**Found on the way.** The simulation found that a node which had lost a page of
an old tree discarded every later frame when it restarted, acknowledged commits
included. Clients reported a rollback. Recovery now goes on without old trees'
lost pages.

### 9.12 W9: specifications

- **Model.** `tla/ClientNode.tla` has two clients, a witness and a node that can
  show any client anything next. Clients refuse what is forged or replayed.
  Those that asked the witness agree on one history and see all that it had
  confirmed to others. Four weakened versions fail, as they should.
- **Traces.** Real clients and a real witness face a node that keeps several
  histories and switches between them at random. The model has to give the
  same answers. The nightly run checks fresh traces.
- **macOS** runs the full test suite weekly and on request, not on every change:
  GitHub counts its minutes ten times for private repositories.

The model is checked within small bounds and takes signatures and hashes to be
unbreakable.

**Found on the way.** A client could not open its own keys after its program had
restarted, because root keys were only in memory. They now go into a
`SecretStore` ([11](11-capabilities.md) §2.3).

### 9.13 W10: review package

[16](16-review-package.md) describes keys, recovery and shredding as they are
implemented, with known limits and questions for the reviewers.

**The review (D-243).** No third-party review is planned for now. AI agents
attack the four areas of [16](16-review-package.md) instead, each without
being told what the implementer believes. A second agent then tries to
disprove each finding. Only findings that a test reproduces are fixed; the
rest are recorded as refuted or unconfirmed. Auditing the dependencies that
`cargo vet` only records reasons for stays open.

### 9.14 The preview

`kontor` is a client program: it sets up a domain with a printed recovery
code, runs SQL, erases data subjects, does the daily upkeep, adds and removes
devices and people, and recovers on a new device. The README of the code repository shows how to try it.

**Found on the way.** A storage node that restarted no longer found the pages
that a domain's keys are recovered from. No test had restarted the node before
a recovery. Later the simulation found that a restarted node needed the tree
pages of old re-keys, which nobody repairs (seed 1000237): with both copies
rotted, it discarded every later commit.

### 9.15 Retention

Nothing is forgotten by default (D-17). The rows of a table with
`NONCRITICAL RETENTION n DAYS` are sealed for the period of *n* days they were
written in, as if it were a data subject (D-18). Once a period ended *n* days
ago, an admin's client writes what is still current again, for the present
period, and shreds the old one. So history is kept for *n* to 2*n* days, plus the
time until somebody runs the daily upkeep. A domain whose policy asks for more
(D-23) keeps it for longer.

A table can have data subjects too (D-248): its rows are sealed for subject and
period together. A roster, sealed the same way, says which subjects wrote in a
period, so that the period's end finds even those whose rows were deleted.
Forgetting a subject shreds each of its periods. A period's end costs one
shred per subject who wrote in it.

### 9.16 The first red team

Four agents attacked the code (D-243): as a lying storage node, through keys,
recovery and membership, through erasure, and over the network. Four more
then tried to disprove each of their 19 findings with tests. They confirmed
18, though many were narrower than claimed; one could not be shown without a
modified client. 15 are fixed; 3 are recorded as limits, and so is the
one that needs a modified client. Each that is fixed has a test that
reproduced it first and now shows that the attack fails
(`crates/kontor-kv/tests/redteam_*.rs`).

Fixed:

- **A lying node.** The client's copy of the log could keep frames it had
  never checked, and so roll a device back or lock it out. Clients and
  restarted nodes did not check that a commit is sealed under the current
  epoch (D-126). A node's clock ahead made retention shred early (D-244).
- **Requests.** A read pass worked for every request: its holder could fill
  the disk, and reclaim the pages of rewrites before their re-certification,
  which lost committed data. Passes are for reading now (D-229); a reclaim
  needs an admin's signature, which the tombstone keeps (D-121), and pages
  of staged rewrites count as in use. Empty pages grew to whole pages before
  any check; one address could take every connection; receipts waited for
  the next read, however long (D-238 said a minute, which now holds).
- **Keys and recovery.** An applicant could join as another principal and
  then not be removed. A thief with a stolen admin key could revoke the
  admin a recovery had just made (D-245). A removed device kept its recovery
  share (D-246). Changing the plan took no more holders than recovering
  (D-128).
- **Erasure.** A device that had followed a shred but not read it wrote under
  the retired generation, and lost its whole transaction; clients counted
  writes differently. A transaction that read a row before its subject's
  shred could write it back after. Subjects of different tables and types
  shared names (D-247).

Recorded as limits ([16](16-review-package.md)): a holder's sign of life can
be logged again until the next slot; a witness keys logs by origin name, so
two domains under one name share a head; keys of shredded rows stay in older
trees until a re-key; a member running a modified client can send a shredded
subject's secret again.

**Dependencies.** Three more agents reviewed the riskiest dependencies, and two
others reproduced each of their findings; all eight held, two of them
narrower than claimed. Six are fixed: builds no longer take an AWS-LC installed
on the build machine or link prebuilt objects; libcrux runs its portable code,
as §8 of [09](09-cipher-suites.md) says, where its build scripts had
switched on AVX2 and NEON; MLS key packages last, since OpenMLS checked them
against each member's clock and an expired one split the group; MLS changes
run on one thread, so the same entropy makes the same change (D-99); and a
small-order Ed25519 key is no TLS identity. The code repository's
`supply-chain/agent-reviews.md` lists them and what is only recorded. These
are reviews, not audits.

### 9.17 For later

- **Opening a domain** checks its whole log each time, at about 0.14 ms for each
  commit. The log itself is read from the node once: `kontor` keeps a copy, and
  refuses a node whose log does not continue it.
- **Recovery without a client.** A node that restarts alone cannot tell that
  its newest commits are missing if every copy rotted: one of 1,500 simulated
  histories. A witness tells its clients.
- **Accepting a loss.** A log that lost acknowledged data is always refused.
  Opening one deliberately needs the restore path of
  [12](12-time-and-operations.md).
