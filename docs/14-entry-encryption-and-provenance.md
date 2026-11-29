# 14 — Entry Encryption, Re-keying, and Provenance

Status: **Draft for review**. Replaces D-144 and D-147, revises D-120,
D-142, D-146, and D-158 (decisions D-163 to D-172). Written after the third
review showed the layered scheme was unsound when patched piecemeal.

## 1. Goals

One coherent design for how row data and pages are encrypted, re-keyed, and
proven, satisfying together:

1. Readers can always derive every key they are entitled to.
2. Delegates can navigate partition trees but read only rows from their
   granted windows (D-7, D-126).
3. Deterministic rebuilds (D-115) produce byte-identical pages, with no key
   or nonce reuse even when rebuilds diverge.
4. Forward secrecy, member removal, resealing, and suite migration can
   re-key history (D-8, D-81, D-98).
5. Readers can verify that each row is authentic **and current**, cheaply,
   including after shredding and re-keying (D-14, D-142).
6. Per-subject erasure is complete within a bounded time (D-18, D-122).
7. Oblivious reads leak nothing through failures (D-158).

## 2. Two layers, two key families (D-163)

| Layer | Protects | Key | Who holds it |
|-------|----------|-----|--------------|
| **Structure** | Page wrapper: tree shape, keys and separators, child references, entry metadata | Per-partition **structure key**, one per epoch | Members of the partition, and delegates for the epochs their grant spans |
| **Entry** | Row contents (values) | Per-partition **entry key** for the *submission window*, combined with the **subject key** for subject-sealed tables | Members; delegates only for granted windows |

```
epoch_key   E      (daily, from MLS, D-44)
structure   S_e  = KDF(E, "kontor/v1/structure" || partition_id)
window      W_w  = KDF(E, "kontor/v1/window"    || window_index)     -- hourly
entry base  K_w  = KDF(W_w || subject_secret?, "kontor/v1/entry" || partition_id)
                   -- subject_secret present only for SEALED BY SUBJECT rows
```

- A delegate can walk any tree page wrapped in an epoch its grant spans,
  but can open only entries whose window it holds. Tree shape and keys are
  visible to it; values outside its windows are not.
- An entry belongs to the window in which it was **submitted** for ordering.
  Data submitted in a window a delegate holds is data of that window, which
  is the delegation semantics (this resolves the D-146 concern).

## 3. Synthetic-IV encryption at both layers (D-164)

Both layers use the same construction, which fixes the D-147 error (page
keys must be derivable without the plaintext):

```
siv     = PRF(layer_key, "kontor/v1/siv" || associated_data || plaintext)   -- 32 B, stored
key     = KDF(layer_key, "kontor/v1/key" || associated_data || siv)
cipher  = AEAD(key, nonce = 0, associated_data, plaintext)
```

- The **siv is stored** (page header or entry header). A reader holding the
  layer key derives `key` from it and decrypts, then recomputes the siv from
  the plaintext and rejects any mismatch.
- The siv is a **keyed** PRF, so it cannot be used to confirm a guessed
  plaintext without the key.
- Identical inputs give identical ciphertext (deterministic rebuilds match
  byte for byte); different plaintexts give different keys, so a fixed nonce
  is safe in every suite, including AES-256-GCM. No random salts are needed.

## 4. Entries are copied, never re-encrypted, by rebuilds (D-165)

- A log record's payload is an encrypted **entry**. A rebuild copies entry
  ciphertext verbatim into leaf pages; only the structure layer is new.
- Per-entry overhead: siv (32) + tag (16) + window index (8) + provenance
  reference (§6, about 44) ≈ **100 bytes**. Small-row workloads should
  batch values into one entry (for example columnar time-series chunks).
  This overhead is part of the M0 leaf-encoding benchmarks (Q-10.1).

## 5. Tree horizon: trees are a bounded cache (D-166)

The committed log is the authoritative history (D-115). Trees are a cache
of it with a bounded lifetime.

- Tree pages older than the **tree horizon** (default 30 days) are reclaimed
  with signed tombstones (D-121), and their structure keys are destroyed.
- Time travel beyond the horizon is served by rebuilding the requested past
  state from the log, from the nearest retained checkpoint. Checkpoints are
  rebuilt periodically under the current structure key.
- **Consequence for erasure.** Tree separators necessarily contain key
  values, since ordered range scans need them. This replaces the D-122 row
  "separators use opaque row IDs", which made ordered range scans
  impossible. After a subject is shredded, any rebuild cannot include that
  subject's rows (their entries no longer decrypt). Separators derived from
  the subject therefore disappear from every tree **within one tree
  horizon**, and erasure of tree structure is complete once the horizon has
  passed.

## 6. Provenance: per-transaction Merkle commitments (D-167)

- Each record `r_i` in a transaction gets a **hiding commitment**
  `c_i = H("kontor/v1/commit" || r_i || blind_i)`, where `blind_i` is 32
  random bytes stored inside the encrypted entry.
- The `c_i` form a Merkle tree with **one subtree per subject** (plus one for
  non-subject records), whose root is `R`.
- The author signs a **content statement** that does not depend on any
  ciphertext:

  ```
  sign(author, "txn" || partition_id || author_id || seq || R
               || blinded_read_set || blinded_write_set || V || H(manifest))
  ```

  This one signature replaces the D-120 "two signatures": it stays valid
  through any re-encryption. Only `H(manifest)` refers to the original
  ciphertext, and re-certification records (D-120, D-143) chain the old
  manifest to its replacement.
- **Leaf entries** carry `(log position, record index, c_i)`. A reader
  fetches each transaction's signed statement and commitment list once, and
  verifies and caches it. It then checks each row by recomputing `c_i` from
  the decrypted entry and its Merkle path.
- **Shredding** one subject destroys that subject's `blind_i` values and
  payloads. The commitments `c_i` remain but reveal nothing, and the other
  subjects' rows still verify.
- **CRDT values** carry a digest of the `(position, index)` pairs that
  contributed. Readers trust the cross-checked rebuild (D-116) for the merged
  value and can verify fully by replaying those records.

## 7. Currency: the last-writer map (D-168)

Provenance proves that a row was written by its author; it does not prove the
row is the **latest** version. A rebuilder could serve a superseded or
deleted row that still verifies.

- Storage nodes maintain an authenticated map from **blinded row ID** to the
  **log position of its last write**, built entirely from blinded write sets
  they already see.
- The map's root is included in the quorum-signed domain commit root (in
  single-node mode, co-signed by witnesses, D-125).
- For every row it uses, a reader checks that the entry's log position
  equals the map value for that row's blinded ID, using a Merkle proof
  (batched per query). Deleted rows map to a tombstone position.
- This closes substitution and resurrection without log replay, and leaks
  nothing beyond the blinded write sets nodes already see.

## 8. Re-keying history: audited migration (D-169)

Used for forward secrecy, member removal, resealing (D-81), and suite
migration (D-98).

1. Members re-encrypt log entries from old windows into undelegated
   **archive windows** under the current epoch. Payloads and `blind_i` are
   unchanged, so every `c_i`, `R`, and content signature still verifies.
2. A re-certification record maps old log segments and manifests to the new
   ones. It is signed by a threshold of domain admins (D-143) and
   cross-checked by an independent member.
3. Trees are rebuilt from the migrated log (or simply age out, §5).
4. Old window keys are destroyed once the migration completes; that is
   where forward secrecy comes from.

Resealing moves rows to new partition logs. The migration records each moved
record's old position alongside its new one, so provenance survives the move.

## 9. Offline and relayed writes (D-170)

- On reconnect, a client re-encrypts queued entries under the **current
  submission window** and submits them (D-146). The content signature (§6)
  does not depend on ciphertext, so it is kept unchanged.
- A **relaying member** (peer sync of mergeable keyspaces, D-40) may perform
  that re-encryption and submission on behalf of an absent author, adding its
  own submission signature. Authorship stays provable through the author's
  content signature.
- A device removed while offline cannot obtain current keys, and nothing it
  signed after its revocation in the control log is accepted (D-155).

## 10. Page format changes (D-171)

Header, all fields AEAD associated data:

| Field | Size | Notes |
|-------|------|-------|
| `magic`, `format_version`, `suite_id` | 8 | As before |
| `domain_id`, `keyspace_id`, `partition_id` | 48 | Partition ID is blinded (D-148) |
| `author_id` | 16 | Log pages: author key ID; tree pages: zero |
| `page_no` | 8 | Log pages: author sequence number; tree pages: page number |
| `version` | 8 | Tree pages: the log position the rebuild ends at; log pages: zero |
| `epoch` | 8 | Structure-key epoch |
| `siv` | 32 | Synthetic IV (§3) |
| **Total** | **128** | |

- Log pages are identified by `(partition_id, author_id, seq)`, which is
  unambiguous across devices, re-enrollments, and restores.
- **Rebuild capability.** Rebuild manifests (D-148) must carry a rebuild
  capability distinct from write capability, issued only to members. Storage
  nodes reject rebuild manifests from delegates (enforces D-145).
- **Typestate** (replaces 10 §5):
  `RawPage → Page<Verified>` (hash) `→ Page<Opened>` (structure layer)
  `→ Entry<Sealed> → Entry<Current>` (last-writer map, §7)
  `→ Entry<Opened>` (entry layer) `→ Entry<Verified>` (commitment, §6).
  Only `Entry<Verified>` reaches query execution.

## 11. Oblivious reads (D-172, revises D-158)

- **Full replicas.** Oblivious keyspaces are fully replicated, with no
  erasure coding, so any replica can answer a PIR query over whole pages.
- **Fan-out with no visible failure.** Every PIR query goes to f + 1
  replicas, so at least one is honest. Each answer is verified against
  the signed root (verifiable PIR plus hash checks), and the client uses a
  verified one. A failed verification **causes no client-visible
  behavior**: no retry, no report, nothing linked to the read. Misbehaviour
  is detected only by read-independent scrubbing and audits, so a node that
  corrupts a page learns nothing about whether it was read.
- **Fixed shape.** Each query fetches exactly the padded maximum for tree
  depth, log tail, provenance statements, and last-writer proofs.
- **Cost.** (f + 1) full-keyspace scans per fetched page; the D-159 size
  warning includes the factor of f + 1.

## 12. Open questions

- Q-14.1: Tree-horizon default and checkpoint cadence, set from benchmarks.
- Q-14.2: Authenticated map structure for the last-writer map (sparse
  Merkle tree versus Merkle B-tree) and its proof size per query.
- Q-14.3: Which verifiable-PIR construction to use, given client hint sizes
  and WASM performance.
