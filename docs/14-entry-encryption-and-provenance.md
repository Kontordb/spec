# 14 — Entry Encryption, Re-keying, and Provenance (M1 scope)

Status: **Draft, revision 4** (fixes from the revision-2 review, D-178 to
D-186, and the revision-3 confirmation review, D-187 to D-191). Replaces D-144 and D-147 and revises D-120,
D-122, D-126, D-142, D-146, D-151, and D-158 (decisions D-163 to D-172,
revised in place, plus D-177). Revision 1 drew two critical findings
in a focused review. Revision 2 narrows what M1 promises (D-177), keeps the
parts that review judged sound, and fixes the rest.

## 1. What M1 promises, and what it defers (D-177)

| Guarantee | M1 | Deferred to |
|-----------|----|-------------|
| Delegation | Per partition and per **epoch** (daily). A delegate sees the partition's key set and the values written in its granted epochs | Hourly, row-level windows: a later milestone, designed and reviewed separately. *M2 delegates per hour: [17](17-m2-plan.md) §9.10* |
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
  blinded sets, signatures) is data that storage nodes verify; entries inside
  them are encrypted. So no log-level key exists that could be destroyed by
  mistake, which fixes the revision-1 finding that destroying tree keys
  destroyed the log.
  - **Padding (D-183).** Entries are padded to fixed size classes, and
    pages to the fixed page size, so entry boundaries and exact sizes are
    hidden. Commitments and Merkle paths are inside entries.
  - **Remaining leakage, documented:** number of transactions, their size
    class, timing, author ID, and the sizes of their blinded read and write
    sets (how many rows each touches).
  - **Layout (D-190).** A log page holds the envelope then the padded
    entries. The envelope (two hybrid signatures, about 6.7 KB, plus
    blinded sets) may exceed small page sizes; it then continues in
    overflow log pages with `page_index` continuing, all covered by the
    submitter's manifest.
- **Tree pages** are wrapped under `S_e` for the epoch of the **log position
  the rebuild ends at**, not the wall-clock epoch of the rebuilder, so
  rebuilders on either side of a rotation produce identical pages (D-179). Structure keys are retained like epoch keys, and are destroyed only
  by re-key migration (§7).
- A **delegate** for epochs *e₁…e₂* receives `S_e` and `N_e` for those
  epochs. It can walk trees built in those epochs and see the partition's
  **key set**: index keys and separators, which span all history. It can
  read **values** only for entries submitted in those epochs. Grants state
  this explicitly. Partitions whose key values are themselves sensitive
  should be sealed more finely (D-117).
- Delegates also see every row's last-write and provenance positions, which
  form a write-timing history; grants state this too (D-180).
- **Subject rows (D-180).** By default delegates cannot read subject-sealed
  rows. A grant may name specific subjects and include their subject
  secrets; such delegates are a documented shredding residue under the
  "already read" limit (D-119).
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
  `0x0002`, and HMAC-SHA-384 (truncated) and HKDF-SHA-384 in `0x0003`.
- **FIPS status (D-181).** Safety rests on a unique derived key per message,
  not on an SP 800-38D IV construction (the derived IV is neither §8.2.1 nor
  §8.2.2). An IV computed outside the validated module may also not be an
  approved service. Suite `0x0003` is therefore labeled **FIPS-aligned**
  until a CMVP testing laboratory has given a position on the construction.
- **Associated data.**
  - Tree page: the full header (§9), with the `siv` field set to zero.
  - Entry: `partition_id || epoch || author_id || seq || page_index ||
    record_index`. All of these are known when the author encrypts, before
    ordering (D-178).
- Entries carry a random 32-byte `blind` inside the plaintext (§5), so equal
  row values never produce equal entry ciphertexts. Equal tree-page
  ciphertexts occur only for the same page identity and the same contents.

## 4. Rebuilds (D-165)

- Rebuilds copy entry ciphertext verbatim. Only tree pages are new, wrapped
  under `S_e` for the epoch of the rebuild's end position (D-179).
- **CRDT merged values** cannot be copied, because they are computed. They
  are encrypted under the entry key of the rebuild's end-position epoch,
  combined with the subject key for subject rows, so shredding reaches them
  (D-151). Their `blind` and associated data are derived deterministically
  per row (`KDF(N_e, "kontor/v1/merge-blind" || row_id || end_position)`,
  with associated data `partition_id || row_id || end_position`, D-188), so
  equal merged values never produce equal ciphertexts and
  rebuilds stay byte-identical (D-179). They are readable by that epoch's
  delegates; grants say so.
- **Shreds are log events (D-182).** A subject deletion appends a shred
  entry to the partition log, and rebuilds exclude a shredded subject's rows
  from exactly that position.
  - Only principals holding an admin shred grant may append one; the grant
    is recorded in the control log so storage nodes can check it.
  - A shred entry opens a D-118 deletion epoch, as **pending**. It becomes
    **complete** only when cross-checked rebuilds have passed its position
    and the key-destruction conditions of D-118 hold, so no rebuild of an
    earlier span is still outstanding when the subject secret is destroyed.
  - **Subject key generations (D-192).** A shred retires the subject's
    current key generation. Writes for the same subject after the shred use
    a fresh generation, so no rebuild ever needs a destroyed secret. Found
    by model checking ([`tla/Rebuild.tla`](../tla/Rebuild.tla)).
  - A shred's blinded write set is a single per-subject tombstone ID, not
    the subject's row IDs, so nodes cannot group a subject's rows. That
    tombstone ID is the shred's **expected** write set, and the write-set
    check below exempts shred entries from row comparison (D-189).
- **Write-set check (D-185).** Rebuilders compare every transaction's
  blinded write set, and its blinded leaf IDs (D-156, D-175), with the rows
  its decrypted records actually touch. This **detects** an authorized
  writer that under- or over-declared; it cannot undo a conflict decision
  already made. Deterministic rule: a mismatched transaction is applied as
  a no-op by every rebuild **and every replay**, including readers applying
  the log tail, flagged in the rebuild manifest, and attributed to its
  author. Delegates, who cannot check subject rows, defer to the next
  cross-checked tree for those rows (D-189).
- **Replay across a completed shred (D-195).** Every rebuild manifest
  records a per-transaction verdict (applied or no-op). A replayer that
  cannot decrypt a shredded subject's records checks every row it can and
  takes the recorded, cross-checked verdict for the rest; a contradiction is
  flagged as rebuilder misbehaviour. Since a shred completes only once
  cross-checked rebuilds pass it (D-182), every affected transaction has a
  verdict. Residual trust: two colluding rebuilders, as in §6.
- Per-entry overhead: siv 32, tag 16, leaf reference (author ID 16, seq 8,
  page index 4, record index 2, last-write position 8), plus a Merkle path
  of 32 bytes × log₂(records per transaction) inside the entry. Roughly
  120 bytes for small transactions; measured in the M0 leaf-encoding
  benchmarks (Q-10.1).

## 5. Provenance (D-167)

- Each record `r_i` gets a hiding commitment
  `c_i = H("kontor/v1/commit" || r_i || blind_i)`. `blind_i` lives inside
  the encrypted entry; under subject keys for subject rows (D-151).
- The commitments form one Merkle tree with root `R`. Revision 1's
  per-subject subtrees are dropped: hiding commitments already keep other
  rows verifiable after a shred, and the subtrees revealed how many subjects
  a transaction touched.
- **Author content statement**, which does not depend on any ciphertext:
  `sign(author, "txn" || blinded_partition_id || author_id || seq || R ||
  blinded_read_set || blinded_write_set || V)`.
- **Submitter statement.** Whoever submits the transaction (the author, or
  a relaying member, §8) signs `H(content statement) || H(manifest)`. This
  keeps the D-123 binding between the transaction and its pages even after
  re-encryption, which fixes the revision-1 manifest finding.
- **Self-submitted transactions (D-226).** An author submitting
  its own transaction leaves the content statement unsigned: its submitter
  statement covers it, saving one signature per transaction. Re-encryption
  by anyone else carries the author's original submitter statement in the
  new manifest as proof of authorship.
- **Leaf entries** carry `(author_id, seq, page_index, record_index)` and the
  log position, so readers can rebuild the entry's associated data without
  fetching the log (D-190). A reader fetches
  the transaction's statement once, verifies it, and caches it. It then
  checks `c_i` against `R` using the record's Merkle path, which is stored
  **inside** the encrypted entry, so nodes cannot see which record's path a
  reader uses (D-183).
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

1. Members derive, **for each re-keyed epoch e**, a fresh entry key `N'_e`
   and structure key `S'_e` from a one-time `rekey_secret`:
   `N'_e = KDF(rekey_secret, "kontor/v1/rekey-entry" || partition_id || e)`,
   `S'_e = KDF(rekey_secret, "kontor/v1/rekey-structure" || partition_id || e)`.
   Each is stored as its **own deletion-tree leaf** (step 5), and
   `rekey_secret` is destroyed immediately after derivation, so it never
   becomes a long-lived key and each epoch can later be destroyed on its own
   (D-187). Entries are re-encrypted under `N'_e` for their original epoch,
   so delegation scope survives re-keying: a delegate of the current epoch
   still reads only the current epoch (D-184). `blind_i`, the commitments,
   and the author content statements are unchanged, so they still verify.
2. Members rebuild every retained tree version that references old entries,
   wrapping each under `S'_e` for its end-position epoch, or mark it for
   reclamation, so that no live tree depends on keys about
   to be destroyed.
3. An admin-threshold re-certification record (D-143) maps the old log
   segments and manifests to the new ones. It is cross-checked by an
   independent member.
4. The **old epoch keys themselves** are destroyed, along with every key
   derived from them. Destroying only derived keys would not give forward
   secrecy.
5. **Retained epoch keys live in a deletion tree (D-186).** Historical epoch
   keys are not wrapped under a long-lived keyspace key, because copies of
   that wrapping would survive in history and backups. They are leaves of a
   key-deletion tree with the same custody rules as the deletion root
   (D-118), so destroying one really destroys it. When re-keying follows a
   member removal, the deletion-tree root is **rotated before** any new
   leaves are inserted, so the removed member's old root cannot unwrap them
   (D-187).
6. **Residue, documented.** The static-recovery-code residue (D-152) applies
   to re-keying as well: someone holding a printed code and an old recovery
   slot archived by a malicious node could recover pre-re-key epoch keys.

Resealing moves rows to new partitions, and the migration records each
moved record's old and new positions. Currency (§6) is rebuilt by the
post-migration rebuild; no storage-node map needs repopulating.

## 8. Offline and relayed writes (D-170)

- On reconnect, queued entries are re-encrypted under the current epoch's
  entry key and submitted. The author content statement is kept, and a new
  submitter statement covers the new manifest (§5).
- A relaying member may submit on behalf of an absent author in mergeable
  keyspaces, signing the submitter statement itself.
- **Dedup and pre-check (D-185, D-191).** A `(partition_id, author_id, seq)`
  counts as used only once storage shards have verified that transaction's
  author content statement. An invalid submission under someone else's
  author ID therefore cannot burn their sequence number, while a relay and a
  reconnecting author still cannot both apply the same valid transaction. Before a
  transaction's conflict entries count, storage shards must verify both the
  author content statement and the submitter statement, plus the
  submitter's write or relay capability.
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
- **Per-kind manifests and index keys (D-178).** Log manifests and the
  storage-node segment index key log pages on
  `(partition_id, author_id, seq, page_index)` and tree pages on
  `(partition_id, page_no, version)`. Log manifests are signed by the
  submitter (§5), revising D-148's "author-signed".
- Tree-page layout: 140-byte header, encrypted body, 16-byte tag, so the
  body is `page_size − 156` bytes.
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
