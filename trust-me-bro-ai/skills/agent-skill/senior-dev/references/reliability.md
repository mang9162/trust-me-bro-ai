# Reliability

Sources (Google, Site Reliability Engineering — the SRE book):
- Monitoring Distributed Systems — https://sre.google/sre-book/monitoring-distributed-systems/
- Handling Overload — https://sre.google/sre-book/handling-overload/
- Addressing Cascading Failures — https://sre.google/sre-book/addressing-cascading-failures/
- Service Level Objectives — https://sre.google/sre-book/service-level-objectives/

A reliable service keeps working at peak load and when what it calls fails,
shows when it is broken, and comes back after an incident.

## Check — can you tell it's broken (monitoring)

- **The four golden signals** are measured for what the change serves: latency
  (failed requests tracked apart from successful ones), traffic, errors (a 200
  with the wrong content counts too), saturation (how full the scarcest resource
  is).
- **A failure path has a signal** — a metric or log someone will see. An error
  swallowed with nothing recorded → flag.
- **Alerts are for what users feel** and someone can act on — not for every
  internal cause.
- **A target** (SLO) exists for what users notice — e.g. 99% of checkouts under
  1 s — and the change doesn't quietly break it. None stated → ❓.

## Check — peak load (overload)

- **Every call out has a deadline** (timeout), not an endless wait, and the time
  left is passed down to the next call.
- **Retries** are capped per request (about 3), use randomized exponential
  backoff, happen at one layer only, and skip errors that won't succeed on retry.
  Three retries at four layers is 64 calls on the database.
- **Under overload the service degrades or sheds** — serves a cheaper answer, or
  rejects early and cheaply — instead of queueing without limit. Queues stay
  short.
- **Limits per client**, so one caller can't use up everyone's capacity.
- **Load is tested** up to the limit, sudden and gradual, before a known peak (a
  sale, a campaign) — not found out on the day.

## Check — coming back (recovery)

- **A bad release can be undone** — rolled back or switched off without a new
  build.
- **Health checks** tell "the process is up" apart from "it can serve".
- **After a restart or failover** load ramps up (caches warm) instead of hitting
  a cold service at full traffic.
- **A step that failed half-way** can be retried or repaired, not left with data
  half-written (see `cap.md` for the cancel-or-go-on choice).
