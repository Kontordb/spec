# 12 — Time and Operations

Status: **Draft**. Addresses review finding 14 (missing topics).

## 1. Time (D-131, D-132)

Daily and hourly rotations (D-44), delegation windows (D-126), the offline
window (D-56), liveness checks (D-27), and policy-change delays (D-128) all
need time, but wall clocks are untrusted (11 §2.1).

- **Log time (D-131).** In clusters, every control-log entry carries the
  median of the clock readings of the 2f + 1 replicas that ordered it. The
  median is robust to up to *f* lying replicas. All expiries, windows, and
  rotations are evaluated against log time, never against a single clock.
- **Single-node and crash-only modes (D-131).** The node's time is
  cross-checked against several signed Roughtime servers or the domain's
  witnesses (D-125). Disagreement beyond a bound is flagged and audited.
- **Offline devices (D-132).** An offline device uses the last log time it
  saw as a floor. Expiries and windows are re-checked by nodes against log
  time when it reconnects; anything that expired in the meantime is
  rejected then.
- Log time is monotonic by construction: a new entry's time is at least its
  predecessor's.

## 2. Long-term key rotation and revocation (D-133 to D-135)

- **Identity keys (D-133).** User and device signing keys rotate yearly and
  immediately on suspicion of compromise. The new key is signed by the old
  key and by a domain admin, and the change is recorded in the committed
  log.
- **Node keys (D-134).** A compromised storage or ordering node is revoked
  by a signed control-log entry (D-150) from the operator plus the quorum, removed from the
  replica set (§4), and its signatures are accepted only up to the
  revocation point.
- **Old signatures (D-135, D-155).** Validity is decided by **order**, not by
  claimed time: anything ordered before a key's revocation in the control
  log stays valid; anything ordered after it is rejected, whatever time it
  claims. Offline writes therefore cannot be backdated past a revocation.

## 3. Backup, restore, and upgrades (D-136 to D-138)

- **Restore forward only (D-136).** Restoring a backup appends a signed log
  entry "restored to root R" after the current head. It is never a rewind,
  so client rollback protection (D-124, D-125) stays intact. History between
  R and the restore remains in the audit log, and clients see the restore
  as a visible event.
- **Rolling upgrades (D-137).** Nodes run mixed versions during a rollout;
  each release speaks the previous wire-protocol version (N-1). New
  features activate only when a quorum signals readiness through the control log (D-150).
- **Verified binaries (D-138).** Releases are reproducible, signed, and
  published to a transparency log. Operators and nodes verify a binary
  before running it, and nodes announce their verified version when
  joining.

## 4. Cluster and schema operations (D-139 to D-141)

- **Reconfiguration (D-139).** Changing the replica set or the fault budget
  *f* goes through a logged joint-consensus transition in which both the old
  and the new quorum must agree, so safety holds throughout. It is specified
  in TLA+ and trace-validated before M3.
- **Schema migrations (D-140).** Schema versions are recorded in the log.
  Additive changes (new columns, new tables) apply immediately; changes that
  rewrite data run as background migrations, like resealing (D-81).
  Changing a keyspace's mode (serializable or mergeable) means migrating to
  a new keyspace.
- **Abuse by authorized clients (D-141).** Rate and size limits apply per
  session credential (D-153), so nodes enforce them without learning
  identities, inside each domain's quota (D-49). Repeated aborts or invalid
  signatures trigger backoff and are audited, and domain admins can suspend
  a principal's write capability.
- **Traceable read credentials (D-174, revises D-153).** Members obtain
  group-signature-style session credentials: unlinkable to storage nodes,
  but a domain-held trapdoor, opened only by a threshold of domain admins
  and audited, can attribute a session to its principal for read audit
  (D-15). Issuance is limited per principal, and a reader's credentials can
  be revoked, which also lets admins suspend a reader (D-141).

## 5. Open questions

- Q-12.1: The unit and encoding of log time (for example, milliseconds since
  the Unix epoch as a big-endian `u64`). `kontor-types` defines `LogTime`
  once this is settled.
