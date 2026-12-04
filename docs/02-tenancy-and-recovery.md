# 02 — Tenancy and Key Recovery

Status: **Draft**.

## 1. Tenants are domains (D-9, D-21)

Kontor must serve organizations, individual users, SaaS customers, and device
or edge fleets (D-9). Rather than four features, Kontor has one primitive:

> A **domain** is a key hierarchy plus members, an access policy, a recovery
> policy, a retention policy, and resource quotas.

Domains nest:

```
SaaS vendor            Organization          Device fleet         Person
 └─ Customer            └─ Team               └─ Site              (single domain)
     └─ User                └─ User               └─ Device
```

- **Cryptographic isolation.** Domains do not share keys. An access-control
  bug cannot leak data across domains, because the other domain's keys are
  simply not present.
- **Nesting is explicit key wrapping (D-22).** A parent can read a child only
  if the child's policy wraps its keys to the parent. A SaaS vendor does not
  automatically read its customers' data.
- **Policy floors (D-23).** A parent may impose minimum policies on children
  (recovery, escrow, retention, audit). Floors are signed, shown to every
  member, and a child cannot go below them; a child can never be silently
  downgraded.
- **Raising a floor (D-48)** on an existing child requires acceptance by the
  child's admins. If they refuse, the parent can only end the relationship;
  it cannot impose the floor or gain access.
- **Sharing is an explicit grant.** Cross-domain sharing wraps specific
  keyspace or epoch keys to the other domain, signed by an authorized member.
- **Two kinds of administrator.**
  - *Operator* (runs storage nodes): capacity, quotas, scheduling, placement.
    Cannot read or forge data.
  - *Domain admin* (a member with admin grants): membership, keys, policies.

## 2. Membership and group keys

- Membership changes are MLS commits (D-24). Removing a member rotates the
  epoch; re-encryption of existing pages is lazy and policy-driven
  ([01](01-architecture-trust-and-keys.md) §5).
- Every membership and policy change is signed and recorded in the domain's
  audit log.

## 3. Resource isolation

- Quotas per domain on storage, request rate, and commit bandwidth, inherited
  down the nesting tree.
- Fair scheduling on storage nodes keyed by domain ID, so one noisy tenant
  cannot starve others.
- **Metering (D-49).** Operators see only aggregate per-domain counters per
  billing period (bytes stored, requests, commits), with no per-keyspace or
  per-principal breakdown.
- Storage nodes see per-domain sizes and activity. That is accepted leakage
  (see [00](00-vision-and-threat-model.md) §3.2); padding and batching
  reduce it.

## 4. Recovery: a configurable policy per domain (D-10)

Because keys stay with clients, a lost key means lost data unless recovery is
designed in. Each domain has a **signed recovery policy**: a boolean formula
over recovery methods. Example:

```
recover(root) :=  any 2 of { laptop, phone, yubikey }
               OR 3 of 5 { trustee_a .. trustee_e }
               OR escrow(acme-legal)
```

Supported methods:

| Method | Mechanism |
|--------|-----------|
| Multi-device enrollment | Each enrolled device or hardware token holds a wrapped copy or share |
| Threshold recovery | Root key split by linear secret sharing into k-of-n shares held by trustees |
| Escrow | Share wrapped to an escrow party chosen by the domain |
| None | No recovery. Must be chosen explicitly, with a warning |

- **Enforced by cryptography, not servers.** The policy compiles to a secret
  sharing scheme over its access structure. Storage nodes hold only
  encrypted shares, if anything.
- **Trustee replacement (D-228).** When trustees or the policy change, a
  member's device makes a new recovery key and sends out new shares. The old
  shares become useless, and no key is ever reconstructed for it.
- **Changing the policy is harder than recovering (D-128).** A policy change
  needs a stricter threshold than recovery itself (for example two devices,
  or a device plus a recovery code), so one compromised device cannot weaken
  recovery.
- **Change delay and alerts (D-128).** Policy changes take effect only after
  a delay (default 72 hours) with alerts to every enrolled device and
  trustee, so a thief can be stopped in time.
- **No escrow to the parent (D-128).** A policy floor may require escrow, but
  never to the parent domain itself or to its operator. This keeps D-22 and
  the SaaS "never the vendor" default intact.
- **Root rotation (D-128).** After any recovery or suspected compromise the
  domain root key rotates, re-wrapping downstream keys, and old copies stop
  being valid.
- **Defaults per domain kind (D-25):**

  | Domain kind | Default recovery policy |
  |-------------|-------------------------|
  | Person | Any other enrolled device, OR a printed recovery code |
  | Organization | 2-of-3 admins |
  | Device / edge site | Re-enrollment by the parent domain |
  | SaaS customer | 2-of-3 customer admins; never the vendor |

- **No data without recovery (D-26).** A domain cannot hold data until at
  least one recovery path is set up and verified, unless the owner explicitly
  chooses "None" and acknowledges the warning.
- **Liveness checks (D-27).** Trustees and devices periodically prove they
  still hold their shares (for example every 90 days) without revealing
  them. The domain is warned when the policy is at risk of becoming
  unsatisfiable.

## 5. Open questions

None outstanding.
