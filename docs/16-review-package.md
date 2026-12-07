# 16 — Review Package: Keys, Recovery and Shredding

Status: **Draft**. Input for a security review: for now by AI agents told to
attack it (D-243), later by people outside the project. It describes what the
code does, including where that differs from the specification. Nobody outside
the project has reviewed it.

What M2 added (delegation, offline writes, extensions, the browser,
anchoring, the bindings, releases) is in [18](18-review-package-m2.md).

## 1. What to review

| Question | Section |
|----------|---------|
| Can a storage node learn plaintext or keys, alone or with people who are not members? | §3, §4 |
| Can a removed member read what is written after its removal? | §4 |
| Can fewer holders than the recovery plan asks for recover the keys? | §5 |
| Is data unreadable after it is shredded, except as §6 admits? | §6 |

Out of scope: the query engine, storage formats beyond what is encrypted in
them, denial of service, and traffic analysis. Storage nodes see sizes, timing,
who connects, and which blinded identifiers conflict
([00](00-vision-and-threat-model.md) §3.2).

**Adversaries.** The storage node is malicious: it can keep everything it was
ever sent, and show each client what it likes. Former members keep the keys
they had. Single devices, recovery codes and trustees can be stolen or turn.
Members who are still trusted can read what they hold keys for.

## 2. Building blocks

| Purpose | V1-CHACHA | V1-AES | V1-FIPS |
|---------|-----------|--------|---------|
| Encryption | XChaCha20-Poly1305 | AES-256-GCM-SIV | AES-256-GCM |
| Hash, PRF, key derivation | BLAKE3 | BLAKE3 | SHA-384, HMAC, HKDF |
| Signatures | Ed25519 and ML-DSA-65, both must verify | same | same |
| Key encapsulation | ML-KEM-1024 | same | same |

- **Synthetic IVs.** Every record, page and wrapped key is encrypted
  deterministically: the IV is a PRF of the associated data and the plaintext,
  and each message gets its own key from it
  ([14](14-entry-encryption-and-provenance.md) §3).
- **Domain separation.** Each hash, PRF and KDF input starts with one of 31
  labels, and each part is preceded by its length.
- **MLS** (RFC 9420): OpenMLS with the suite
  `MLS_256_MLKEM1024_AES256GCM_SHA384_MLDSA87` on Kontor's own adapter. The
  adapter implements HPKE for this suite from the primitives.
- **Transport:** TLS 1.3 with X25519MLKEM768. Confidentiality does not depend
  on it, except that it hides which client asks for what.

Only OpenMLS, the TLS library and the primitives are other people's code. The
compositions, the Shamir implementation and the HPKE adapter are Kontor's.

## 3. Key hierarchy

```
root key            in memory and the device's own key file only
└─ key tree         binary, 20 levels; each key wraps its children
   └─ leaves, per partition:
      ├─ blinding key B       keys identifiers the node compares
      ├─ epoch key E_e        one per epoch
      │   ├─ S_e = KDF(E_e, partition)    tree pages
      │   └─ N_e = KDF(E_e, partition)    records
      ├─ S'_e, N'_e           replace E_e once the partition is re-keyed
      └─ subject secret s     N_e,s = KDF(N_e, s) for a data subject's rows
```

- Every device has a key tree of its own, with a root of its own. The wrapped
  tree is in the client's storage, not on the storage node.
- **Destroying a key** replaces every key between its leaf and the root. The new
  root is stored first, then the new tree, then the old root is destroyed. Old
  copies of the tree can no longer be opened.
- **Root storage.** `SecretStore` is a capability. `FileSecrets` uses a file
  that only its owner can read and overwrites old contents, which flash storage
  and copy-on-write file systems may still keep. There is no keychain or secure
  element behind it yet.

## 4. Group keys

Epoch keys and the other leaves are random. Whoever makes one sends it to the
domain's MLS group through the control log:

1. A fresh 256-bit key `k` is sent as an MLS application message.
2. The new leaves are wrapped under `k`, each bound to its label.
3. If the domain has a recovery plan, `k` is also sealed to the recovery key's
   inbox (§5).

The device's MLS state is stored under its root key, which changes every time.

All three parts are one control entry, with the hybrid signature of an active
member. The order of the log decides between devices that act at once.

- **Adding a device** sends it every key the sender holds. It can read history.
  Its application is signed with its principal's key, and its MLS credential
  must name that principal, who has no other device in the group: members
  refuse a change that gives a principal two.
- **Removing one** starts an MLS epoch and then a new epoch key in each
  partition. Until the second step, the removed device can read new writes if
  the storage node lets it.
- **Re-keying** ([14](14-entry-encryption-and-provenance.md) §7) encrypts a
  partition's history under new keys and destroys the old ones. It matters if a
  removed member's copy of the keys, but not of the data, is the worry.

Known limits:

- MLS messages have no classical signature, and no classical key exchange
  backs up ML-KEM. The control entry around them has both signatures.
- A partition's blinding key never changes. A former member who sees the node's
  data can tell whether a key it can guess was written.
- Every member's device holds every key of the domain. Narrower access needs a
  child domain (D-240).
- Devices that stay offline keep old keys until they follow the log.

## 5. Recovery

The **recovery key** `R` is random and lives only while a member's device makes
a **slot**:

1. All leaves are wrapped under `R`.
2. `R` is split by the plan's rule: Shamir's scheme over GF(256), nested up to
   four deep.
3. Each share is sealed to its holder with ML-KEM-1024.
4. Shares and wrapped leaves are stored as pages on the storage node. The
   control log records their hashes and the **inbox**, a public key derived
   from `R` to which later keys are sealed (§4).

**Holders** are devices, printed codes, trustees, escrow parties or the parent
domain. All of a holder's keys come from one 256-bit secret, written as 56
digits.

**To recover**, a new device asks holders, who open their shares, seal them to
that device, and sign an approval naming it and the slot. The device rebuilds
`R`, opens the slot, then the keys logged since. The log accepts it as an admin
only with approvals that satisfy the plan. It makes a new slot and rotates all
epochs.

A restore names the admins the new device replaces and revokes them in the
same entry; for 72 hours only another restore can revoke the new admin
(D-245). A holder that is a device names its principal: once the principal is
revoked, its approvals no longer count, and the slot that removing a member
makes gives it no share (D-246).

**Changing the plan** takes an admin, one more holder's approval than it takes
to recover (where the plan has one more), and the plan's delay (72 hours by
default). Any admin can cancel it.

Known limits:

- Holders have to check for themselves whose device is asking.
- Shares are not verifiable. An admin's device can store a slot that does not
  work. Holders notice only if their own share fails to open.
- The delay is counted by the storage node's clock, checked against what it
  signed before (D-237), and by a device that has its own clock, against that
  (D-244): a lying node can then delay a change, but not hurry it.
- A holder's sign of life (D-27) names the slot, not a time: any member can log
  it again until the next slot, which is made daily.
- The plan and the holders' public keys are in the clear in the control log.

## 6. Shredding

A data subject's rows need both the epoch's key and the subject secret `s`.

1. An admin with a shred grant orders the **shred** in the partition's log. The
   node sees a blinded tombstone, not whose rows they are.
2. From that position on, reads and rebuilds leave the rows out. New rows of the
   same subject use a new secret. Every client reads the shreds it follows
   before it reads or writes again, so all count the same writes. A
   serializable transaction that read before the shred conflicts with it.
3. When the active rebuilders have passed the shred, an admin's device
   destroys `s`, replaces the recovery slot, erases the old one, and logs that
   the shred is **complete**. Other devices destroy `s` when they read that.

What can still bring shredded data back:

| Who has | and | can |
|---------|-----|-----|
| Enough holder keys for the plan | an old slot that the node claims to have erased | read it (D-152) |
| A device that was offline since | its own root key | read it until it follows the log |
| A domain the partition was shared with | its own key and the share it was sent | read it, if it does not destroy the key |
| Anyone who copied `s` or the plaintext before | — | read it (D-119) |

A subject has a kind and a typed value (D-247): erasing patient 42 does not
touch staff member 42, unless both tables name the same kind of subject.

Keys outlive the rows in one place: tree pages are sealed with the epoch's key,
and their leaf keys and separators are row keys, which hold primary-key and
indexed values. Older trees keep them until a re-key
([14](14-entry-encryption-and-provenance.md) §10). A member with a modified
client that kept `s` can also send it to the group again, and honest devices
take it until they next tidy their keys.

**Where this falls short of the specification:**

- D-152 names printed codes as the one kind of holder that cannot rotate. In
  the code **no holder rotates**, so the first row applies to all of them. Only
  a new plan with new holder keys ends it, for slots made from then on.
- A deletion is logged as complete once one admin's device has dropped the key
  (D-242). Others may not have followed yet.

Dependencies were reviewed by AI agents, not audited: the code repository's
`supply-chain/agent-reviews.md` says what they found. Two of the fixes matter
to §4: MLS key packages never expire, since OpenMLS checked them against each
member's clock, and changes are made on one thread, so that the same entropy
makes the same change.

## 7. Questions for the reviewers

1. Is wrapping under deterministic encryption sound for every key in §3, given
   that all of them are uniformly random?
2. Is it safe to send one key to both MLS and the recovery inbox (§4, step 3)?
   Does it weaken what MLS promises about past and future keys?
3. Shares are sealed with a key derived from the encapsulated secret, the
   ciphertext and a purpose, but not the domain, the slot or the holder. Can a
   node gain anything by moving sealed shares between slots?
4. Should holder keys rotate where they can (devices, trustees), so that the
   first row of §6's table shrinks to printed codes?
5. Should key encapsulation be hybrid, as signatures are?
6. Should sharing be verifiable, to catch slots that do not work?

## 8. Where to look

| Subject | Code (`Kontordb/kontor`, `crates/`) | Tests |
|---------|------|-------|
| Primitives, derivations, labels | `kontor-crypto` (`CONSTANT_TIME.md` for timing) | known answers in `kat.rs` |
| Key tree and root storage | `kontor-client/src/keytree.rs` | `kontor-kv/tests/sim.rs`, with failing writes and crashes |
| Group keys | `kontor-client/src/group.rs`, `kontor-mls` | `kontor-kv/tests/messages.rs` |
| Recovery | `kontor-client/src/recovery.rs`, `kontor-log/src/recovery.rs`, `kontor-crypto/src/recovery.rs` | same |
| Shredding, re-keying | `kontor-client/src/rebuild.rs`, `rekey.rs` | same, and `tla/Rebuild.tla` |
| What a malicious node can do | `kontor-witness` | `kontor-kv/tests/messages/byzantine.rs`, `tla/ClientNode.tla` |

Dependencies are pinned. `cargo vet` records why each is there and who
publishes it. Some count as safe to deploy because organizations whose audits
Kontor imports trust their publishers, and a script found no sign of ambient
authority in 33 of them (`supply-chain/README.md`). **Nobody at Kontor has
reviewed their code**, so the reviewers should treat that as open.
