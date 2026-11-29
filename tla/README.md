# TLA+ models

Small models of the doc 14 mechanisms, checked with TLC before workstreams
W4–W6 are unblocked. Each model with a mode flag is also run with the
**earlier, rejected rule** to show the check catches the problem the rule
change fixed.

| Model | Checks | Decisions | Result |
|-------|--------|-----------|--------|
| `Rebuild.tla` (`MCRebuild.cfg`) | Accepted trees equal the spec fold of the log despite one faulty rebuilder; shreds respected; no rebuild ever needs a destroyed subject secret | D-116, D-182, D-185, D-189, D-192 | Passes (2.1 M distinct states, exhaustive within bounds) after the D-192 fix |
| `Dedup.tla` (`Dedup_verified.cfg`) | No transaction applied twice; no valid transaction's sequence number burned by forged submissions or relays | D-185, D-191 | Passes |
| `Dedup.tla` (`Dedup_ordering.cfg`) | Same, under the earlier dedup-at-ordering rule | — | Fails `NoBurn`, as expected |
| `KeyCustody.tla` (`KeyCustody_TRUE.cfg`) | Destroyed epoch keys stay destroyed against a full archive; removed members cannot read leaves created after removal | D-118, D-186, D-187 | Passes |
| `KeyCustody.tla` (`KeyCustody_FALSE.cfg`) | Same, without rotating the root on member removal | — | Fails `RemovedLockedOut`, as expected |

## Findings from model checking

- **Subject key generations (D-192).** The first `Rebuild` run found that
  after a subject is shredded, a new write for the same subject would need
  the destroyed subject secret, blocking rebuilds. Fix: a shred retires the
  subject's current key generation, and later writes use a fresh one.

## Running

```
java -cp tla2tools.jar tlc2.TLC -deadlock -config <model>.cfg <module>.tla
```

Models are deliberately small (two rows, three rebuilders with one faulty,
logs of length three) and bounded with state constraints. They check the
logic of the rules, not performance.
