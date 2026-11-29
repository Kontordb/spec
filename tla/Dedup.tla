------------------------------ MODULE Dedup -------------------------------
(***************************************************************************)
(* Doc 14 §8 (D-185, D-191): a (partition, author, seq) triple counts as   *)
(* used only after storage shards verify the author content statement.    *)
(* A co-writer may forge invalid submissions under another author's ID,    *)
(* and a relay may resubmit valid transactions.                            *)
(*                                                                         *)
(* Mode "verified" is the specified rule; mode "ordering" is the earlier   *)
(* rule (dedup at ordering), kept to show why it was changed.              *)
(*                                                                         *)
(* Checks:                                                                 *)
(*   AtMostOnce - no (author, seq) is applied twice.                       *)
(*   NoBurn     - once everything submitted has been processed, every      *)
(*                valid transaction has been applied.                      *)
(***************************************************************************)
EXTENDS Naturals, Sequences, FiniteSets

CONSTANTS Authors, Attacker, MaxSeq, Mode

ASSUME Attacker \in Authors
ASSUME Mode \in {"verified", "ordering"}

Txn == [author: Authors, seq: 1..MaxSeq, valid: BOOLEAN]

VARIABLES submitted,   \* set of transactions submitted (multiset not needed)
          queue,       \* ordered but not yet verified, in order
          orderedKeys, \* keys seen at ordering (used only in "ordering" mode)
          used,        \* keys whose valid transaction has been applied
          applied      \* sequence of applied transactions

vars == <<submitted, queue, orderedKeys, used, applied>>

Key(t) == <<t.author, t.seq>>

Init == /\ submitted = {}
        /\ queue = <<>>
        /\ orderedKeys = {}
        /\ used = {}
        /\ applied = <<>>

\* Ordering. In "ordering" mode, a key already seen at ordering is rejected
\* (the submission is dropped). Queue length is bounded for model checking.
TryOrder(t) ==
  /\ Len(queue) < 4
  /\ IF Mode = "ordering" /\ Key(t) \in orderedKeys
     THEN UNCHANGED <<queue, orderedKeys>>
     ELSE /\ queue' = Append(queue, t)
          /\ orderedKeys' = orderedKeys \cup {Key(t)}
  /\ UNCHANGED <<used, applied>>

\* An honest author submits its own valid transaction.
AuthorSubmit(a) ==
  /\ a # Attacker
  /\ \E s \in 1..MaxSeq :
       LET t == [author |-> a, seq |-> s, valid |-> TRUE] IN
       /\ t \notin submitted
       /\ submitted' = submitted \cup {t}
       /\ TryOrder(t)

\* The attacker forges an invalid submission under any author's ID: it
\* cannot produce that author's signature.
Forge ==
  /\ \E a \in Authors \ {Attacker}, s \in 1..MaxSeq :
       TryOrder([author |-> a, seq |-> s, valid |-> FALSE])
  /\ UNCHANGED submitted

\* A relay resubmits an already submitted valid transaction.
Relay ==
  /\ \E t \in submitted : TryOrder(t)
  /\ UNCHANGED submitted

\* Storage shards verify the head of the queue. Invalid transactions are
\* no-ops; a valid transaction applies unless its key is already used.
Verify ==
  /\ queue # <<>>
  /\ LET t == Head(queue) IN
       /\ queue' = Tail(queue)
       /\ IF t.valid /\ Key(t) \notin used
          THEN /\ used' = used \cup {Key(t)}
               /\ applied' = Append(applied, t)
          ELSE UNCHANGED <<used, applied>>
  /\ UNCHANGED <<submitted, orderedKeys>>

Next == \/ \E a \in Authors : AuthorSubmit(a)
        \/ Forge
        \/ Relay
        \/ Verify

Spec == Init /\ [][Next]_vars

AtMostOnce ==
  \A i, j \in 1..Len(applied) : i # j => Key(applied[i]) # Key(applied[j])

\* When the queue is drained, every submitted valid transaction is applied.
\* (A valid transaction that was never ordered counts as burned.)
NoBurn ==
  queue = <<>> =>
    \A t \in submitted : \E i \in 1..Len(applied) : Key(applied[i]) = Key(t)
=============================================================================
