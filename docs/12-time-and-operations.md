# 12 — Time and Operations

Status: **Draft**. Addresses review finding 14 (missing topics).

## 1. Time (D-131, D-132)

Daily and hourly rotations (D-44), delegation windows (D-126), the offline
window (D-56), liveness checks (D-27), and policy-change delays (D-128) all
need time, but wall clocks are untrusted (11 §2.1).

- **Log time (D-131).** In clusters, every committed log entry carries the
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
  by a signed log entry from the operator plus the quorum, removed from the
  replica set (§4), and its signatures are accepted only up to the
  revocation point.
- **Old signatures (D-135).** Signatures made before a key's logged
  revocation remain valid, because the log proves when they were made.
  Signatures after it are rejected.
