# 14 — Entry Encryption, Re-keying, and Provenance (M1 scope)

Status: **Draft, revision 2.** Replaces D-144 and D-147 and revises D-120,
D-122, D-126, D-142, D-146, D-151, and D-158 (decisions D-163 to D-172,
revised in place, plus D-177). Revision 1 drew two critical findings
in a focused review. Revision 2 narrows what M1 promises (D-177), keeps the
parts that review judged sound, and fixes the rest.

## 1. What M1 promises, and what it defers (D-177)

| Guarantee | M1 | Deferred to |
|-----------|----|-------------|
| Delegation | Per partition and per **epoch** (daily). A delegate sees the partition's key set and the values written in its granted epochs | Hourly, row-level windows: a later milestone, designed and reviewed separately |
| Currency (row is latest) | Rebuilders record each row's last-write position inside the encrypted tree, and the cross-check (D-116) confirms it | A storage-node-verifiable map, only once it can be designed without leaking reads |
| Oblivious reads (D-158) | Not available | M4, designed and reviewed in isolation |
| Tree lifetime | Trees kept indefinitely (path copying); no tree horizon | Revisited with M0 benchmarks |
| Keep-forever log, per-subject shredding, provenance, synthetic-IV encryption | Yes | — |

Each deferred guarantee returns only as its own reviewed design. None of
them may be added back as a patch to this document.

## 2. Keys (D-163)

```
epoch_key  E_e   (daily, from MLS, D-44)
structure  S_e = KDF(E_e, "kontor/v1/structure" || partition_id)      -- tree page wrappers
entry      N_e = KDF(E_e, "kontor/v1/entry"     || partition_id)      -- entry contents
subject    entry key for SEALED BY SUBJECT rows:
           N_e,s = KDF(N_e || subject_secret, "kontor/v1/entry-subject")
```

- **Log pages have no outer wrapper.** Their envelope (author, sequence,
  blinded sets, hiding commitments, signatures) is data that storage nodes
  already see and verify. Entries inside them are encrypted. So no
  log-level key exists that could be destroyed by mistake, which fixes the
  revision-1 finding that destroying tree keys destroyed the log.
- **Tree pages** are wrapped under `S_e` for the epoch in which they were
  built. Structure keys are retained like epoch keys, and are destroyed only
  by re-key migration (§7).
- A **delegate** for epochs *e₁…e₂* receives `S_e` and `N_e` for those
  epochs. It can walk trees built in those epochs and see the partition's
  **key set**: index keys and separators, which span all history. It can
  read **values** only for entries submitted in those epochs. Grants state
  this explicitly. Partitions whose key values are themselves sensitive
  should be sealed more finely (D-117).
- An entry belongs to the epoch in which it is **submitted for ordering**.

## 3. Synthetic-IV encryption (D-164)

Used for tree pages and entries alike:

```
siv    = PRF(k, "kontor/v1/siv" || ad || plaintext)       -- 32 B, stored
key    = KDF(k, "kontor/v1/key" || ad || siv)
iv     = KDF(k, "kontor/v1/iv"  || ad || siv)  truncated to the AEAD nonce size
cipher = AEAD(key, iv, ad, plaintext)
```

- `siv` is stored; a reader with `k` derives `key` and `iv`, decrypts, then
  recomputes `siv` and rejects a mismatch. It is keyed, so it does not let
  anyone confirm a guessed plaintext.
- Per suite: PRF and KDF are BLAKE3 keyed and `derive_key` in `0x0001` and
  `0x0002`, and HMAC-SHA-384 (truncated) and HKDF-SHA-384 in `0x0003`. The
  FIPS suite's IV is produced by this deterministic derivation, following
  the deterministic IV construction of NIST SP 800-38D §8.2.1, rather than
  a fixed zero IV.
- **Associated data.**
  - Tree page: the full header (§9).
  - Entry: `partition_id || epoch || log position || record index`.
- Entries carry a random 32-byte `blind` inside the plaintext (§5), so equal
  row values never produce equal entry ciphertexts. Equal tree-page
  ciphertexts occur only for the same page identity and the same contents.

## 4. Rebuilds (D-165)

- Rebuilds copy entry ciphertext verbatim. Only tree pages are new, wrapped
  under the current `S_e`.
- **CRDT merged values** cannot be copied, because they are computed. They
  are encrypted under the current epoch's entry key and are readable by
  that epoch's delegates. They are current state by nature, and grants say
  so.
- **Shreds are log events.** A subject deletion appends an entry to the
  partition log, and rebuilds exclude a shredded subject's rows at exactly
  that position. Rebuilders therefore agree regardless of when each one
  learned of the deletion, which fixes the cross-check divergence from
  revision 1.
- **Write-set check.** Rebuilders compare every transaction's blinded write
  set with the rows its decrypted records actually touch. A mismatch is
  flagged in the rebuild manifest and attributed to the author. This closes
  the gap where an authorized writer could under-declare its write set and
  make a stale row look current.
- Per-entry overhead (siv 32, tag 16, provenance reference §5) is about
  80 bytes, and is part of the M0 leaf-encoding benchmarks (Q-10.1).

## 5. Provenance (D-167)

- Each record `r_i` gets a hiding commitment
  `c_i = H("kontor/v1/commit" || r_i || blind_i)`. `blind_i` lives inside
  the encrypted entry; under subject keys for subject rows (D-151).
- The commitments form one Merkle tree with root `R`. Revision 1's
  per-subject subtrees are dropped: hiding commitments already keep other
  rows verifiable after a shred, and the subtrees revealed how many subjects
  a transaction touched.
- **Author content statement**, which does not depend on any ciphertext:
  `sign(author, "txn" || partition_id || author_id || seq || R ||
  blinded_read_set || blinded_write_set || V)`.
- **Submitter statement.** Whoever submits the transaction (the author, or
  a relaying member, §8) signs `H(content statement) || H(manifest)`. This
  keeps the D-123 binding between the transaction and its pages even after
  re-encryption, which fixes the revision-1 manifest finding.
- **Leaf entries** carry `(log position, record index)`. A reader fetches
  the transaction's statement once, verifies it, and caches it. It then
  fetches the record's Merkle path from the log envelope and checks
  `c_i` against `R`.
- **Mergeable keyspaces.** A CRDT merged value is authenticated by the
  cross-checked rebuild (D-116), not per record. This revises D-142 for
  mergeable keyspaces. Full verification by replay remains available.

## 6. Currency inside the tree (D-168)

- Each leaf entry also records the position of its row's **last write** as
  of the rebuild, and each rebuild manifest records the log position the
  rebuild ends at.
- A reader trusts the cross-checked tree for rows up to that position, then
  applies the partition log tail after it, which it verifies through the
  hash chain (D-149) and freshness proof (D-176).
- **Residual trust:** two colluding members, both acting as rebuilders, could
  serve a stale row. This is documented. Any member can detect it by replay,
  and the rebuild signatures attribute it.
- Nothing is revealed to storage nodes beyond what they already see.

## 7. Re-keying history (D-169)

Used for forward secrecy, member removal, resealing (D-81), and suite
migration (D-98):

1. Members re-encrypt log entries under the current epoch's entry key.
   `blind_i`, the commitments, and the author content statements are
   unchanged, so they still verify.
2. Members rebuild every retained tree version that references old entries,
   or mark it for reclamation, so that no live tree depends on keys about
   to be destroyed.
3. An admin-threshold re-certification record (D-143) maps the old log
   segments and manifests to the new ones. It is cross-checked by an
   independent member.
4. The **old epoch keys themselves** are destroyed, along with every key
   derived from them. Destroying only derived keys would not give forward
   secrecy.

Resealing moves rows to new partitions, and the migration records each
moved record's old and new positions. Currency (§6) is rebuilt by the
post-migration rebuild; no storage-node map needs repopulating.

## 8. Offline and relayed writes (D-170)

- On reconnect, queued entries are re-encrypted under the current epoch's
  entry key and submitted. The author content statement is kept, and a new
  submitter statement covers the new manifest (§5).
- A relaying member may submit on behalf of an absent author in mergeable
  keyspaces, signing the submitter statement itself.
- Under epoch delegation, data submitted in an epoch belongs to that epoch
  (§2). This replaces D-126's "no re-encryption into delegate windows" for
  M1.
- Devices revoked while offline cannot obtain current keys, and anything
  they submit after the revocation is rejected (D-155, D-173).

## 9. Page format (D-171)

| Field | Size | Notes |
|-------|------|-------|
| `magic`, `format_version`, `suite_id` | 8 | |
| `domain_id`, `keyspace_id`, `partition_id` | 48 | Partition ID blinded (D-148) |
| `author_id` | 16 | Log pages: author key ID; tree pages: zero |
| `seq` | 8 | Log pages: author sequence number; tree pages: zero |
| `page_index` | 4 | Log pages: index within the transaction's pages; tree pages: zero |
| `page_no` | 8 | Tree pages: page number; log pages: zero |
| `version` | 8 | Tree pages: log position the rebuild ends at |
| `epoch` | 8 | Key epoch |
| `siv` | 32 | Tree pages only (log pages are unwrapped); zero otherwise |
| **Total** | **140** | |

- Log pages are identified by `(partition_id, author_id, seq, page_index)`.
- Rebuild manifests carry a member-only **rebuild capability**, which storage
  nodes check (enforces D-145).
- **Typestate:** `RawPage → Page<Verified>` (hash against manifest, parent,
  or chain) `→ Page<Opened>` (tree pages only) `→ Entry<Sealed> →
  Entry<Opened> → Entry<Verified>` (commitment and content statement). Only
  `Entry<Verified>` reaches query execution.

## 10. Index keys and erasure (revises D-122)

- Index keys and separators sit in the structure layer, under `S_e`.
  Secondary-index **entries** (their values) are under the subject key, as
  before.
- **Separator residue.** Subject-derived separators clear from the current
  tree at the next full rebuild after a shred. They persist in historical
  tree versions until those are rebuilt or reclaimed. Domains can run an
  explicit **deep erasure**: rebuild or reclaim historical tree versions,
  with time travel then served by log replay. Until deep erasure runs, the
  residue is documented.

## 11. Open questions

- Q-14.1: Full-rebuild and deep-erasure cadence and cost, from M0
  benchmarks.
