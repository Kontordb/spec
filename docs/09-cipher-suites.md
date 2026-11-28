# 09 — Cipher Suites

Status: **Draft**. Structure decided (D-93 to D-97). Implements D-31 to D-33,
D-43, D-45.

## 1. Identifiers (D-93)

Every serialized structure that involves cryptography (pages, signatures,
wrapped keys, IR, audit entries) begins with a **2-byte suite ID** (`u16`,
big-endian) from the Kontor registry.

| Range | Use |
|-------|-----|
| `0x0000` | Reserved, always rejected |
| `0x0001`–`0xFEFF` | Registered suites |
| `0xFF00`–`0xFFFF` | Experimental; rejected by release builds |

Suites are whole: a suite fixes every algorithm, and algorithms are never
mixed individually (D-33). A deprecated suite stays readable but cannot be
used for new writes.

## 2. Version 1 suites

| | `0x0001` V1-CHACHA | `0x0002` V1-AES | `0x0003` V1-FIPS |
|---|---|---|---|
| Purpose | Default without AES hardware | Default with AES hardware | Regulated organizations (D-96) |
| KEM (D-31) | ML-KEM-1024 | ML-KEM-1024 | ML-KEM-1024 |
| Signature (D-32) | Ed25519 + ML-DSA-65 | Ed25519 + ML-DSA-65 | Ed25519 + ML-DSA-65 |
| AEAD | XChaCha20-Poly1305 | AES-256-GCM-SIV | AES-256-GCM |
| Hash / Merkle | BLAKE3 | BLAKE3 | SHA-384 |
| KDF | BLAKE3 `derive_key` | BLAKE3 `derive_key` | HKDF-SHA-384 |
| Blinding MAC | BLAKE3 keyed | BLAKE3 keyed | HMAC-SHA-384 |

- **Security levels (D-94).** ML-KEM-1024 (NIST category 5) because history
  is kept forever (D-17) and the KEM has no classical fallback (D-31).
  ML-DSA-65 (category 3) for signatures, which can be re-issued under a new
  suite during migration.
- **Hash per suite (D-95).** BLAKE3 in the performance suites; SHA-384 and
  HKDF in the FIPS suite.
- **FIPS suite (D-96).** Built only from NIST-approved algorithms (FIPS 203,
  FIPS 204, FIPS 186-5 for Ed25519, FIPS 180-4, SP 800-38D, SP 800-56C).
  AES-GCM-SIV is not NIST-approved, so the FIPS suite uses AES-256-GCM.
  Certification of a specific build is a separate, later effort.
- The suite for a domain is chosen at creation (D-45); `0x0001` or `0x0002`
  is picked by detected hardware unless the domain requires `0x0003`.

### 2.1 Sizes

| Item | Bytes |
|------|-------|
| ML-KEM-1024 encapsulation key / ciphertext | 1568 / 1568 |
| ML-DSA-65 public key / signature | 1952 / 3309 |
| Ed25519 public key / signature | 32 / 64 |
| Hybrid signature (both components) | 3373 + header |

## 3. Hybrid signatures (D-97)

```
signed_bytes = "kontor/v1/sig" || suite_id || context_label || message
signature    = suite_id || ed25519(signed_bytes) || ml_dsa_65(signed_bytes)
```

- Both components sign the **same** domain-separated bytes, and a
  signature is valid **only if both verify**.
- The suite ID is inside `signed_bytes`, so a signature cannot be stripped to
  one component or replayed under another suite. No suite permits
  single-component signatures.
- `context_label` comes from a fixed registry (for example `txn`, `grant`,
  `root`, `ir`, `audit`), so a signature made for one purpose can never
  verify for another.
- ML-DSA is used in its hedged (randomized) mode, drawing randomness from the
  `Entropy` capability (D-66).

## 4. Key encapsulation and wrapping

- Keys are wrapped to principals with HPKE (RFC 9180) using ML-KEM-1024 and
  the suite's KDF and AEAD. This tracks the IETF post-quantum HPKE drafts;
  the pinned draft is part of the suite definition.
- MLS (D-24) uses the corresponding ML-KEM MLS cipher suite once
  registered. Until then the draft is pinned the same way.

## 5. Page encryption keys and nonces

To make nonce reuse impossible, including after a crash and retry, every
page write uses a fresh key:

```
page_key = KDF(epoch_key,
               "kontor/v1/page" || domain_id || keyspace_id
               || page_no || version || salt)       -- salt: 32 random bytes
```

- The salt is stored in the page header and drawn from the `Entropy`
  capability.
- Each key encrypts exactly one page, so a fixed nonce is safe in every
  suite, including AES-256-GCM, which is the least forgiving of nonce reuse.
- The AEAD associated data binds suite ID, domain, keyspace, page number,
  version, and epoch ([01](01-architecture-trust-and-keys.md) §3).

## 5.1 Moving between suites (D-98)

An existing domain can move to a different suite as a background migration,
like resealing (D-81): pages are re-encrypted and re-signed under the new
suite, wrapped keys are re-issued, and old keys are shredded when it
completes. The migration is audited. This is also how a broken algorithm is
retired.

## 6. Domain separation

Every KDF, MAC, and signature input begins with a label from one registry of
context strings (`kontor/v1/<purpose>`). Labels are never reused across
purposes, and the registry lives alongside the suite registry.

## 7. Defended Rust notes

- Each suite is a type implementing a `CipherSuite` trait. The suite ID is an
  associated constant, so mixing suites is a compile error (D-72).
- Secret keys follow [08](08-defended-rust.md) §5.4: no `Clone`, `Debug`, or
  serialization; zeroized on drop; constant-time comparison.
- Primitives come from audited `no_std` crates only (06 §5). Any `unsafe` in
  a primitive crate needs an `UNSAFE.md` entry (D-68).

## 8. Open questions

- Q-9.1: Which audited Rust implementations to adopt for ML-KEM and ML-DSA,
  given that they must be `no_std` and constant-time.
