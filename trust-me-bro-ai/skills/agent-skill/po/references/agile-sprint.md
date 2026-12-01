# Agile Sprint — the PO's job

Sources (Siam Chamnankit, SCK):
- An Agile Approach to Planning — การวางแผนแบบหัวหอม ตอนที่ 2 —
  https://www.sck.co.th/an-agile-approach-to-planning-%E0%B8%81%E0%B8%B2%E0%B8%A3%E0%B8%A7%E0%B8%B2%E0%B8%87%E0%B9%81%E0%B8%9C%E0%B8%99%E0%B9%81%E0%B8%9A%E0%B8%9A%E0%B8%AB%E0%B8%B1%E0%B8%A7%E0%B8%AB%E0%B8%AD%E0%B8%A1-%E0%B8%95%E0%B8%AD%E0%B8%99%E0%B8%97%E0%B8%B5%E0%B9%88-2-35fb3697808e
- ATDD — จะทำอย่างไรให้ชี้นกเป็นนก ชี้ไม้เป็นไม้ —
  https://www.sck.co.th/atdd-%E0%B8%88%E0%B8%B0%E0%B8%97%E0%B8%B3%E0%B8%AD%E0%B8%A2%E0%B9%88%E0%B8%B2%E0%B8%87%E0%B9%84%E0%B8%A3%E0%B9%83%E0%B8%AB%E0%B9%89%E0%B8%8A%E0%B8%B5%E0%B9%89%E0%B8%99%E0%B8%81%E0%B9%80%E0%B8%9B%E0%B9%87%E0%B8%99%E0%B8%99%E0%B8%81-%E0%B8%8A%E0%B8%B5%E0%B9%89%E0%B9%84%E0%B8%A1%E0%B9%89%E0%B9%80%E0%B8%9B%E0%B9%87%E0%B8%99%E0%B9%84%E0%B8%A1%E0%B9%89-91c8c61dd320
- Requirements Development ด้วย User Story (XP) + Test-First Development, SCK A-DAPT Blueprint —
  https://www.sck.co.th/%E0%B8%81%E0%B8%B2%E0%B8%A3%E0%B8%9E%E0%B8%B1%E0%B8%92%E0%B8%99%E0%B8%B2%E0%B8%84%E0%B8%A7%E0%B8%B2%E0%B8%A1%E0%B8%95%E0%B9%89%E0%B8%AD%E0%B8%87%E0%B8%81%E0%B8%B2%E0%B8%A3-requirements-development-%E0%B8%94%E0%B9%89%E0%B8%A7%E0%B8%A2-user-story-xp-test-first-development-%E0%B9%82%E0%B8%94%E0%B8%A2-95254e061f49

## Check

- **Release goal** — the release has a business goal you can measure (e.g. revenue
  up 20% in 3 months). Work that serves no goal → ask why it is here.
- **Scope** — the PO (the "customer" in XP) breaks each business feature into user
  stories and ranks them in one backlog; the development team says how much can be
  finished in the release.
- **Backlog item** — each carries a description, its value / outcome, an estimate
  and its order.
- **The owner orders** — the requirement owner sets the order (what customers use
  most, from real statistics), at every point that has more than one option. The
  team may advise; a team ordering it themselves is a red flag — they don't own the
  requirement.
- **Success first** — Success scenarios are built before Alternative ones. A
  Success flow still too big for one iteration → split the flow further.
- **Definition of Done agreed openly** — the team and the PO agree, openly, what
  "done" means, so there is no argument later. Business and developers can mean
  different things (zero errors, passed UAT, runs on production, works in every
  browser) — each side's must-haves are in it.
- **Acceptance criteria feed the DoD** — a feature that fails any acceptance
  criterion is not done and can't go to production. Don't leave that negotiation
  to release day.
- **Test approach agreed** — test levels, environment and test data are agreed up
  front; what ships is fully tested, functional and non-functional.
- **Estimate in hours, keep a buffer** — tasks are estimated in hours and fill about
  60–70% of capacity; the rest is buffer for surprises.
