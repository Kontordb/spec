# 00 — Vision and Threat Model

Status: **Draft**. See [decisions.md](decisions.md) for the status of each
decision referenced here.

## 1. Vision

Kontor is a multi-model database that:

- **runs anywhere**: laptops, phones, single-board computers, rented VPSes,
  on-prem racks, and clouds, with no requirement for special hardware;
- **never needs to trust the machine it runs on** with plaintext or keys;
- **never loses committed data**, and repairs damage by itself;
- **stays correct when some of its own nodes are malicious**.

The guiding principle: *security comes from cryptography and protocol design,
not from trusting operators, hardware vendors, or the network.*

## 2. Scope of the first release

- Data models: relational, document, graph, key-value, time-series, vector
  (D-2).
- Deployment: single node first, then a distributed cluster, then
  geo-distributed. Embedded operation with sync is also supported (D-3).

## 3. Adversaries

Kontor is designed to withstand all of the following (D-1):

| # | Adversary | Can | Must not be able to |
|---|-----------|-----|---------------------|
| A1 | Compromised host / operator | Read disks and memory of storage nodes, run modified server code, deny service | Read tenant plaintext, forge or silently alter data, roll back or fork history undetected |
| A2 | Network attacker | Observe, drop, delay, replay, and inject traffic | Read or alter data in transit; impersonate nodes or clients |
| A3 | Malicious or over-privileged user | Use legitimately held credentials, or stolen ones | Exceed the access their keys and grants give them; act without leaving an audit trail |
| A4 | Supply chain / code bugs | Introduce bugs or backdoors in Kontor or its dependencies | Turn a single bug into silent data loss or a cross-tenant breach |
| A5 | Bitrot and storage failure | Corrupt, truncate, or lose data on disk; lie about `fsync` | Cause undetected corruption or loss of committed data |

### 3.1 Byzantine nodes

Up to *f* of *3f + 1* storage replicas may behave arbitrarily (A1 or A4). The
system must remain safe (no committed data lost or forged) and live (keeps
committing) under that bound (D-4).

### 3.2 Explicit non-goals and accepted leakage

Stating these plainly is part of the security design.

- **Denial of service by an operator** cannot be prevented. It is mitigated by
  replicating across independent operators.
- **Metadata leakage** to storage nodes: number of domains, approximate data
  sizes, timing of activity, and (unless ORAM is enabled) which pages are
  accessed. See [03](03-storage-integrity-and-resilience.md).
- **Data already read** by a principal or delegate whose access is later
  revoked cannot be "un-read".
- **A compromised client device** holding keys exposes whatever those keys
  protect. Kontor limits the blast radius (scoped keys, epochs, recovery
  policy) but cannot protect plaintext on an endpoint the attacker owns.
- **Single-node mode** cannot provide Byzantine tolerance. It still provides
  confidentiality and tamper/rollback detection by clients (see
  [04](04-transactions-consistency-and-sync.md)).

## 4. Resilience goals

- **Zero data loss** for committed transactions (D-4).
- **Byzantine fault tolerance** in clustered modes (D-4).
- **Self-healing**: detect corruption and repair from replicas or erasure
  coding without operator intervention (D-4).
- Under a network partition, Kontor favors **consistency over availability**
  for serializable keyspaces (D-4). Mergeable keyspaces remain writable
  offline (D-12).

## 5. Open questions

- Q-0.1: Is post-quantum confidentiality ("harvest now, decrypt later") in
  scope for the first release? Proposal P-9 says yes, via hybrid key wrapping.
- Q-0.2: Should side channels on client devices (timing, cache) be in scope
  for the client engine, or treated as endpoint security?
