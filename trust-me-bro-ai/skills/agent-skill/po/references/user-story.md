# User Story

Sources (Siam Chamnankit, SCK):
- Requirements Development ด้วย User Story (XP) + Test-First Development, SCK A-DAPT Blueprint —
  https://www.sck.co.th/%E0%B8%81%E0%B8%B2%E0%B8%A3%E0%B8%9E%E0%B8%B1%E0%B8%92%E0%B8%99%E0%B8%B2%E0%B8%84%E0%B8%A7%E0%B8%B2%E0%B8%A1%E0%B8%95%E0%B9%89%E0%B8%AD%E0%B8%87%E0%B8%81%E0%B8%B2%E0%B8%A3-requirements-development-%E0%B8%94%E0%B9%89%E0%B8%A7%E0%B8%A2-user-story-xp-test-first-development-%E0%B9%82%E0%B8%94%E0%B8%A2-95254e061f49
- ATDD — จะทำอย่างไรให้ชี้นกเป็นนก ชี้ไม้เป็นไม้ —
  https://www.sck.co.th/atdd-%E0%B8%88%E0%B8%B0%E0%B8%97%E0%B8%B3%E0%B8%AD%E0%B8%A2%E0%B9%88%E0%B8%B2%E0%B8%87%E0%B9%84%E0%B8%A3%E0%B9%83%E0%B8%AB%E0%B9%89%E0%B8%8A%E0%B8%B5%E0%B9%89%E0%B8%99%E0%B8%81%E0%B9%80%E0%B8%9B%E0%B9%87%E0%B8%99%E0%B8%99%E0%B8%81-%E0%B8%8A%E0%B8%B5%E0%B9%89%E0%B9%84%E0%B8%A1%E0%B9%89%E0%B9%80%E0%B8%9B%E0%B9%87%E0%B8%99%E0%B9%84%E0%B8%A1%E0%B9%89-91c8c61dd320

A user story (XP) is **requirement + test scenarios** — the business conditions plus
how each one is tested. "As a … I want … so that …" alone is not enough to build
software from.

## Check — the requirement

- **Same picture** — the team and the requirement owner see the same picture, and
  agree how it will be tested. Reading the same document is not seeing the same
  picture.
- **As-is and To-be** — the flow starts from who (the role), then the end-to-end
  steps 01, 02, 03… Both the current flow and the new one are laid out; a To-be with
  no As-is is a common gap.
- **Each changed step has its requirement** — every step the To-be adds or changes
  says what it must do, confirmed with the real owner or a domain expert (e.g.
  accounting, legal).
- **Unfold each sentence** — one requirement sentence hides variants ("search by
  product name" → by age, price, brand too? combined? exact or partial match?).
  Look at real production data, unfold the variants, and confirm with the owner
  which ones are in.
- **Doubt → ask** — formulas, rounding, money, points: anything unclear goes to the
  domain expert now. A detail that "looks like nothing" comes back as a defect at
  UAT.
- **Acceptance is visible** — what the owner will check when accepting is written
  down, not assumed.

## Check — the test scenarios

- **Test scenario = the condition under test + production-like test data + the
  expected output.**
- **The expected output can be compared** — a real value. "The system works
  correctly" is not an expected result.
- **Success and Alternative** — the end-to-end flow has its Success scenarios
  (usually few) and its Alternative / unsuccessful ones.
- **Every business condition is tested at least once** — each condition traces to
  a scenario.
- **Smallest representative set** — combinations explode into thousands of cases.
  Pick the fewest scenarios that still represent the most important path
  (risk-based), and agree that risk with the owner — the owner can ask for more.
- **Repeatable** — values that change between runs (dates, generated numbers) are
  fixed, so the expected result is the same every run.
- **Non-functional** — tested with its own form or checklist.
