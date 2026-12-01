# Refactoring — code smells

Sources (refactoring.guru):
- Code smells — https://refactoring.guru/refactoring/smells
- What is refactoring / clean code — https://refactoring.guru/refactoring/what-is-refactoring
- When to refactor — https://refactoring.guru/refactoring/when

**Clean code** is obvious to the next programmer, has no duplication, has as few
moving parts as it can, and passes all its tests.

## Check — smells

| group | smells | what it means |
|---|---|---|
| Bloaters | Long Method, Large Class, Primitive Obsession, Long Parameter List, Data Clumps | code grown too big to work with |
| Object-orientation abusers | Switch Statements, Temporary Field, Refused Bequest, Alternative Classes with Different Interfaces | OO principles used wrongly or half-way |
| Change preventers | Divergent Change, Shotgun Surgery, Parallel Inheritance Hierarchies | one change forces many changes elsewhere |
| Dispensables | Comments, Duplicate Code, Lazy Class, Data Class, Dead Code, Speculative Generality | code you could delete and be better off |
| Couplers | Feature Envy, Inappropriate Intimacy, Message Chains, Middle Man | classes tied too tightly, or delegating too much |

- Name the smell and where it is, so the author can look it up.
- **Rule of three** — the same thing done twice is tolerated; the third time,
  refactor.
- Speculative Generality counts — code added "for later" that nothing uses yet.
