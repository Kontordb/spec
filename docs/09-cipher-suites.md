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
- Keys shared between domains do not use HPKE (D-233, proposed).
- MLS (D-24) uses the corresponding ML-KEM MLS cipher suite once
  registered. Until then the draft is pinned the same way.

## 5. Page encryption keys and nonces

> **Superseded.** Page and entry keys are now defined by [14](14-entry-encryption-and-provenance.md) §2–§3 (synthetic IV, D-163, D-164). The text below is kept for history.

To make key and nonce reuse impossible, every page encryption uses its own
key, derived from both the page's identity and its **contents** (D-147):

```
window_key = KDF(epoch_key, "kontor/v1/window" || window_index)   -- hourly (D-126)
page_key   = KDF(window_key,
                 "kontor/v1/page" || domain_id || keyspace_id
                 || page_no || version || salt
                 || H(plaintext))                   -- SIV-style
```

- **Fresh writes** (log records) use a 32-byte random salt from the
  `Entropy` capability.
- **Rebuilt pages** use a salt derived deterministically from the log span
  (04 §2.1), so identical rebuilds are byte-identical.
- Because the plaintext hash is mixed in, two encryptions under the same
  identity and salt but with **different contents** always get different
  keys. Divergent rebuilds (bugs, mixed versions during upgrades) therefore
  never reuse a key with a fixed nonce, even under AES-256-GCM.
- The plaintext hash is not stored; it is recomputed after decryption and
  checked, so it reveals nothing.
- The salt and window index are stored in the page header, and the whole
  header is AEAD associated data ([10](10-page-format.md) §2.1).

## 5.0 Two layers: entries and pages (D-144)

> **Superseded.** Replaced by [14](14-entry-encryption-and-provenance.md) §2 (D-163).

Each row entry is encrypted under a key derived from the **window key it was
written in**; the page is an outer AEAD wrapper over those entries. Rebuilds
re-wrap pages but never re-key entries, so moving an old row into a new page
does not move it into a newer window. A delegate can therefore decrypt only
rows from the windows it was granted, whatever page they sit in.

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
- Engine primitives come from audited `no_std` crates only (06 §5); the
  host-side FIPS provider is the recorded exception (D-100). Any `unsafe` in
  a primitive crate needs an `UNSAFE.md` entry (D-68).

## 8. Implementations (D-99 to D-101)

Survey date: 2026-11-28. Re-check before pinning.

- **Engine PQ library (D-99): `libcrux-ml-kem` / `libcrux-ml-dsa`, portable
  backend**, `default-features = false`, pinned versions.
  - Every operation takes its randomness as an explicit byte-array argument
    (`generate_key_pair([u8; N])`, `encapsulate(pk, [u8; 32])`,
    `sign(sk, msg, ctx, [u8; 32])`). That is an exact fit for no ambient
    authority (D-66): randomness comes only from the `Entropy` capability.
  - `no_std`; builds for wasm32 and bare-metal targets.
  - The portable backend avoids the SIMD intrinsics modules, so no `unsafe`
    from this dependency needs an `UNSAFE.md` entry.
    `default-features = false` alone does not get it: the build scripts turn
    the AVX2 and NEON code on unless `LIBCRUX_DISABLE_SIMD256` and
    `LIBCRUX_DISABLE_SIMD128` are set, which the code repository's
    `.cargo/config.toml` does (found by an agent review, 2026-12-05).
  - Partly formally verified (hax/F*). The scope and some findings in the
    verification are disputed publicly (IACR ePrint 2026/192 and Cryspen's
    response), and there have been several RustSec advisories, all fixed.
    Advisories are tracked with `cargo-audit` in CI.
  - Rejected: `pqcrypto-*` (unmaintained, non-conformant input checks),
    `pqc_kyber` (KyberSlash, unmaintained), `oqs` (C library via FFI, `std`).
  - RustCrypto `ml-kem` / `ml-dsa` are the alternative (zero `unsafe`,
    `no_std`), but are unaudited and gate explicit KEM randomness behind
    `hazmat`.
- **FIPS suite provider (D-100).** No pure-Rust or `no_std` implementation
  holds a CMVP certificate. The FIPS suite (`0x0003`) is therefore provided by
  a **host-side provider** (`aws-lc-rs` with its `fips` feature) behind the
  same `CipherSuite` trait, recorded as a Defended Rust exception: it needs
  `std`, uses C/assembly via FFI, and draws randomness from its own validated
  DRBG. Engine crates are unaffected.
  - At survey time, CMVP certificate #5314 (AWS-LC 3.1) covers ML-KEM but
    not ML-DSA, and the AWS-LC-FIPS 4.x line used by current `aws-lc-rs` is
    still in process. Validation status must be re-checked before release.
  - On platforms where AWS-LC is unavailable (likely wasm32), suite
    `0x0003` uses the same approved algorithms through the engine library:
    FIPS-aligned, not validated. Tooling must state which applies.
  - *As built in M1:* the host-side provider does not exist yet. Suite
    `0x0003` (`V1Fips` in `kontor-crypto`) uses the approved algorithms
    through the RustCrypto crates everywhere: FIPS-aligned, not validated.
- **Independent audit (D-101).** The pinned PQ library version is audited
  independently as part of the 1.0 security audit, before M2 exits.

## 9. Open questions

None outstanding.
