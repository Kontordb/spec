---------------------------- MODULE KeyCustody -----------------------------
(***************************************************************************)
(* Doc 14 §7 (D-186, D-187) and doc 03 §5 (D-118): retained epoch keys are *)
(* leaves of a key-deletion tree. Leaves are wrapped under the current     *)
(* root; every wrapping ever made is archived (a malicious storage node    *)
(* keeps everything). Destroying a leaf rotates the root. Removing a       *)
(* member rotates the root before new leaves are inserted.                 *)
(*                                                                         *)
(* RotateOnRemove = TRUE is the specified rule; FALSE shows the problem.   *)
(*                                                                         *)
(* Checks:                                                                 *)
(*   DestroyedStaysDestroyed - no current member can recover a destroyed   *)
(*                             leaf, even with the full archive.           *)
(*   RemovedLockedOut        - a removed member cannot recover leaves      *)
(*                             created after its removal.                  *)
(* Out of scope (documented residue, D-152): an attacker holding a static  *)
(* recovery code plus an archived old recovery slot.                       *)
(***************************************************************************)
EXTENDS Naturals, FiniteSets

CONSTANTS Members, MaxRoots, MaxLeaves, RotateOnRemove

VARIABLES root,       \* current root number
          holds,      \* holds[m] = set of root numbers member m has held
          active,     \* current members
          removedAt,  \* removedAt[m] = nextLeaf when m was removed (0 if not)
          live,       \* live leaf numbers
          destroyed,  \* destroyed leaf numbers
          createdAt,  \* createdAt[l] = root current when leaf l was created
          archive,    \* set of <<leaf, root>> wrappings ever written
          nextLeaf

vars == <<root, holds, active, removedAt, live, destroyed, createdAt,
          archive, nextLeaf>>

Leaves == 1..MaxLeaves

Init == /\ root = 1
        /\ holds = [m \in Members |-> {1}]
        /\ active = Members
        /\ removedAt = [m \in Members |-> 0]
        /\ live = {}
        /\ destroyed = {}
        /\ createdAt = [l \in Leaves |-> 0]
        /\ archive = {}
        /\ nextLeaf = 1

\* Rotate: a new root; live leaves are re-wrapped under it; only active
\* members learn it. Old roots are discarded by honest members, but anyone
\* may have kept them (holds is cumulative).
Rotate ==
  /\ root < MaxRoots
  /\ root' = root + 1
  /\ holds' = [m \in Members |-> IF m \in active THEN holds[m] \cup {root + 1}
                                                 ELSE holds[m]]
  /\ archive' = archive \cup {<<l, root + 1>> : l \in live}
  /\ UNCHANGED <<active, removedAt, live, destroyed, createdAt, nextLeaf>>

Insert ==
  /\ nextLeaf <= MaxLeaves
  /\ live' = live \cup {nextLeaf}
  /\ createdAt' = [createdAt EXCEPT ![nextLeaf] = root]
  /\ archive' = archive \cup {<<nextLeaf, root>>}
  /\ nextLeaf' = nextLeaf + 1
  /\ UNCHANGED <<root, holds, active, removedAt, destroyed>>

\* Destroy a leaf: it leaves the live set and the root rotates in the same
\* step, so the current root never unwraps it.
Destroy ==
  /\ root < MaxRoots
  /\ \E l \in live :
       /\ live' = live \ {l}
       /\ destroyed' = destroyed \cup {l}
       /\ root' = root + 1
       /\ holds' = [m \in Members |-> IF m \in active
                                       THEN holds[m] \cup {root + 1}
                                       ELSE holds[m]]
       /\ archive' = archive \cup {<<x, root + 1>> : x \in live \ {l}}
  /\ UNCHANGED <<active, removedAt, createdAt, nextLeaf>>

\* Remove a member. With RotateOnRemove, the root rotates in the same step,
\* so the next inserted leaf is wrapped under a root the removed member
\* never held.
Remove ==
  /\ Cardinality(active) > 1
  /\ \E m \in active :
       /\ active' = active \ {m}
       /\ removedAt' = [removedAt EXCEPT ![m] = nextLeaf]
       /\ IF RotateOnRemove /\ root < MaxRoots
          THEN /\ root' = root + 1
               /\ holds' = [x \in Members |-> IF x \in active \ {m}
                                               THEN holds[x] \cup {root + 1}
                                               ELSE holds[x]]
               /\ archive' = archive \cup {<<l, root + 1>> : l \in live}
          ELSE /\ IF RotateOnRemove THEN FALSE ELSE TRUE
               /\ UNCHANGED <<root, holds, archive>>
  /\ UNCHANGED <<live, destroyed, createdAt, nextLeaf>>

Next == Rotate \/ Insert \/ Destroy \/ Remove

Spec == Init /\ [][Next]_vars

\* What a party holding a set of roots can recover from the archive.
Recoverable(rs) == {w[1] : w \in {x \in archive : x[2] \in rs}}

\* Current members discard old roots: they hold only the current one.
DestroyedStaysDestroyed ==
  \A m \in active : Recoverable({root}) \cap destroyed = {}

\* A removed member keeps every root it ever held, and must not recover
\* leaves created after its removal.
RemovedLockedOut ==
  \A m \in Members \ active :
    \A l \in Recoverable(holds[m]) : l < removedAt[m]
=============================================================================
