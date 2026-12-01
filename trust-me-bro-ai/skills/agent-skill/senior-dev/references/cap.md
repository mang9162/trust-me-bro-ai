# Consistency vs Availability (CAP)

Source: Eric Brewer, CAP Twelve Years Later: How the "Rules" Have Changed —
https://www.infoq.com/articles/cap-twelve-years-later-how-the-rules-have-changed/

- **C** — consistency: everyone sees one up-to-date copy of the data.
- **A** — availability: the data can still be read and updated.
- **P** — partition tolerance: the system keeps working when the network between its
  parts is cut.

"Pick 2 of 3" is a simplification — Brewer calls it misleading. Between services,
a cut network or a timed-out call can't be ruled out, so the real choice comes
when it happens: **cancel or wait (keep C, give up A)** or **go on and repair it
later (keep A, risk C)**. Retrying forever is choosing C. The choice is made per
operation or per piece of data, not once for the whole system.

## Check

- **Every call that can time out** (another service, a database, a queue): does
  the design say whether it cancels or goes on? Is that the business's choice?
  Not stated → ❓.
- **Going on (A)** — which rules may break meanwhile (e.g. stock below zero, a
  duplicate order), and how are they repaired after: merge, last write wins, or a
  person?
- **Actions outside the system** (charge a card, send an SMS) — record the intent
  and carry it out after recovery, so it isn't done twice or lost.
- **What the user sees** — while it is unresolved, the user is told the work is in
  progress, not complete.
