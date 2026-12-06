# 01 — Architecture, Trust, and Keys

Status: **Draft**.

## 1. Core model: keys stay with clients, clients run queries (D-6)

Storing only ciphertext on a server makes server-side querying impossible.
Kontor resolves this by moving query execution to where the keys are.

```
 ┌──────────────────────────────┐         ┌───────────────────────────────┐
 │ Client engine (trusted)      │         │ Storage nodes (untrusted)     │
 │  - holds domain keys         │  pages  │  - store encrypted pages      │
 │  - parses & plans queries    │◄───────►│  - order transactions (BFT)   │
 │  - decrypts, executes        │ commits │  - check conflicts on blinded │
 │  - verifies Merkle proofs    │         │    read/write sets            │
 │  - signs every write         │         │  - verify write signatures    │
 └──────────────────────────────┘         │  - scrub, replicate, repair   │
                                          └───────────────────────────────┘
```

- **Client engine.** A single Rust engine, embedded in an application or run
  as a local service. It is the only component that sees plaintext.
- **Storage nodes.** Store, order, replicate, and verify *encrypted* data.
  They never hold tenant keys. They can verify signatures, hashes, and
  capabilities without seeing plaintext.
- **Delegates (optional).** Nodes a domain chooses to trust temporarily with
  scoped keys so queries can run near the data (D-7, §4).

### 1.1 Platform independence (D-5)

No component requires special hardware. Trusted execution environments
(AMD SEV-SNP, Intel TDX, Arm CCA, and similar) are an **optional hardening**
for delegates only: a delegation key may be bound to attested code when an
enclave is available. Nothing in the security argument depends on them.

## 2. Identities

- Every principal (user, device, service, storage node, delegate) has a
  long-term signing key pair.
- **Signatures (D-32):** hybrid Ed25519 + ML-DSA on every transaction,
  grant, and version root. A signature is valid only if both components
  verify. Cost: roughly 3.3 KB per signature with ML-DSA-65.
- **Key encapsulation (D-31):** post-quantum only, ML-KEM, via HPKE
  (RFC 9180) with ML-KEM suites. This defends against harvest-now,
  decrypt-later, which matters because history is kept forever (D-17).
  With no classical component, a future flaw in ML-KEM has no fallback;
  cipher-suite agility is the mitigation.
- **Cipher suites (D-33; concrete suites in [09](09-cipher-suites.md)):** every serialized structure carries a suite
  identifier. Kontor defines a small set of named, versioned suites
  (no mixing individual algorithms). Deprecated suites remain readable but
  not writable; compaction re-encrypts and re-signs under the current suite.
- **Symmetric primitives** (AEAD, hashes) use 256-bit security, which remains
  adequate against quantum attackers.
- **Dependency:** MLS and HPKE cipher suites using ML-KEM are IETF drafts at
  the time of writing. Kontor tracks them and may ship ahead of final
  publication, pinning a specific draft in its suite identifier.

## 3. Key hierarchy

> **Superseded below the epoch key.** Window and per-page keys are replaced
> by per-epoch structure and entry keys; see
> [14](14-entry-encryption-and-provenance.md) §2 (D-163, D-177).

```
Domain root key (never leaves clients; protected by recovery policy, see 02)
 └── Keyspace key
      └── Epoch key  (rotates daily; see §5)
           └── Window key  (hourly; delegates receive only these, D-126)
                └── Per-page data keys (derived)
 └── Blinding key   (keyed hash for blinded identifiers, per sealed partition, D-117)
 └── Grant keys     (wrap keys for other principals or delegates)
```

- **Read access means holding keys.** The granularity of read access is
  therefore the granularity of keys: domain, keyspace, table, column group,
  or row class. Policies that cannot be expressed as a key partition can
  only be enforced by a delegate (see [05](05-query-and-ir.md) §3).
- **Write access is checked by storage nodes.** Every write carries a
  signature and a capability chain. Nodes verify these against the domain's
  signed access policy, expressed over blinded **partition** identifiers.
- **One tree per sealed partition (D-117).** Each sealed partition (for
  example each region under `SEALED BY (region)`) has its own tree, keys,
  committed log, blinding key, and write capability. A writer never touches
  another partition's pages, and a write capability for one partition cannot
  modify another. Queries spanning partitions merge results client-side,
  over only the partitions whose keys the client holds. Constraints spanning
  partitions (for example uniqueness) need a keyspace-wide blinding key held
  by every writer of those partitions, which reveals equality across them to
  those writers; the schema shows this.
- **Pages are encrypted with an AEAD (D-45, D-96).** Three suites ship (see
  [09](09-cipher-suites.md)): XChaCha20-Poly1305 (fast everywhere, including
  CPUs without AES hardware), AES-256-GCM-SIV (fastest with AES hardware,
  nonce-misuse resistant), and a FIPS suite using AES-256-GCM, which is made
  safe by a fresh key per page write (09 §5). The suite is chosen per domain
  at creation; suites are never mixed within a keyspace. The associated data
  is the full page header (format version, suite ID, domain, keyspace, page
  number, version, epoch, siv set to zero; [14](14-entry-encryption-and-provenance.md) §3, §9), so pages cannot
  be swapped, replayed, or moved between domains undetected.
- **Group key distribution (D-24)** within a domain uses MLS (RFC 9420).
  It handles add/remove at logarithmic cost, gives post-compromise security,
  and scales to large groups. MLS needs a single agreed order of membership
  changes ("commits"); Kontor's ordering layer provides it. Offline members
  catch up on reconnect. Implementation candidate: OpenMLS.

## 4. Delegation with temporary scoped sub-keys (D-7)

A domain may grant a **delegation key** to a node so that queries run near
the data. This is useful for analytics, vector search, and large scans. Each
delegation is scoped by:

| Scope | Example |
|-------|---------|
| What | Keyspace `orders`, columns `amount, region` |
| How | Read-only, or read-write |
| When | A bounded set of epochs (a time window) |
| Who | Bound to the delegate's identity key; non-transferable |

Properties:

- **Expiry is enforced by epochs, not by trust.** A delegation covers only
  specific epochs. Data written after expiry is under epoch keys the delegate
  never received.
- **Early revocation** means immediately rotating to a new epoch.
- **Delegated writes** are signed with the delegate's own key plus the
  delegation certificate. The audit log records who acted on whose behalf.
- **Optional enclave binding**: when available, the delegation key is sealed
  to attested code.
- **Windows are real (D-126).** *Deferred in M1 (D-177), which delegated per
  epoch; M2 delegates per hour again: see [17](17-m2-plan.md) §9.10.*
  - Page keys mix in an hourly **window key** derived from the epoch key
    ([09](09-cipher-suites.md) §5). Delegates receive only the window keys
    they are granted, never the epoch key.
  - Storage nodes reject writes under retired epochs and under revoked or
    expired delegation certificates. Revocations are published to the
    plaintext control log (D-150), so every node learns them.
  - Compaction never re-encrypts history into a window a delegate holds.
  - Column-level delegation is allowed only on separately sealed column
    groups; otherwise the grant's scope is whole rows, and the grant says so.
- **Honest limit**: a delegate retains anything it decrypted while it held
  access.

## 5. Epochs and forward secrecy (D-8)

Epoch keys rotate **frequently and automatically (D-44)**:

| Key | Default rotation |
|-----|------------------|
| Member epoch keys | Daily, and on every membership change |
| Delegation keys | Per epoch in M1 (D-177); hourly windows deferred |
| Any key | Immediately on revocation |

Intervals are configurable per keyspace.

What "forward secrecy" can and cannot mean for stored data:

- **Bounded exposure.** A leaked *working* key (delegation, session, or
  epoch) exposes only its epoch window.
- **Post-compromise security.** New epoch keys mix in fresh entropy from MLS
  commits, not just a ratchet of the old key. An attacker who stole a past
  key is locked out of future epochs.
- **Re-encrypt and shred.** Long-lived members must still read old data, so
  old epoch keys are normally retained, wrapped under the keyspace key. For
  true at-rest forward secrecy, background compaction re-encrypts old pages
  under a current epoch, then destroys the old epoch keys after a retention
  window. This is a policy per keyspace, with a compute cost.

## 6. Open questions

None outstanding. Resolved: D-44 (rotation), D-45 (AEAD), D-46 (key
partitioning in schema, see [05](05-query-and-ir.md) §3), D-47 (storage nodes
see a stable, random, opaque domain ID; activity is linkable over time, which
is documented leakage).
