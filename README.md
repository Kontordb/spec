# Kontor

The next-generation database. Successor in spirit to BurrowDB.

A Kontor was a Hanseatic League trading post: the house where merchants
kept their goods and their ledgers, a sibling name to Hafen and Hythe.

Status: vision and specification, in discussion. No code yet.

License: Apache-2.0 / MIT (D-41).

## Specification

| Doc | Topic |
|-----|-------|
| [00](docs/00-vision-and-threat-model.md) | Vision and threat model |
| [01](docs/01-architecture-trust-and-keys.md) | Architecture, trust, and keys |
| [02](docs/02-tenancy-and-recovery.md) | Tenancy and key recovery |
| [03](docs/03-storage-integrity-and-resilience.md) | Storage, integrity, and resilience |
| [04](docs/04-transactions-consistency-and-sync.md) | Transactions, consistency, and sync |
| [05](docs/05-query-and-ir.md) | Data models, query language, and IR |
| [06](docs/06-engineering-and-correctness.md) | Engineering and correctness |
| [07](docs/07-phasing-and-milestones.md) | Phasing and milestones |
| [08](docs/08-defended-rust.md) | Defended Rust: no ambient authority, strongly intentional code |
| [09](docs/09-cipher-suites.md) | Cipher suites |
| [10](docs/10-page-format.md) | Page format |
| [11](docs/11-capabilities.md) | Capability traits |
| [12](docs/12-time-and-operations.md) | Time and operations |
| [13](docs/13-m0-plan.md) | M0 implementation plan |
| [14](docs/14-entry-encryption-and-provenance.md) | Entry encryption, re-keying, and provenance |
| [15](docs/15-m1-plan.md) | M1 implementation plan (draft) |
| [16](docs/16-review-package.md) | Review package: keys, recovery and shredding (draft) |
| [17](docs/17-m2-plan.md) | M2 implementation plan: 1.0 (draft) |
| [18](docs/18-review-package-m2.md) | Review package: what M2 added (draft) |
| [Decisions](docs/decisions.md) | Decision log: decided vs. proposed, and open questions |

In one sentence: clients hold the keys and run the queries; storage nodes
store, order, replicate, and verify encrypted data they cannot read, and stay
correct even when some of them are malicious.
