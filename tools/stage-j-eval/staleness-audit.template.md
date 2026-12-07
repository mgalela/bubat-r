# Stage J Staleness Audit

Target repo: `<repo>`
AGENTS.md generated at: `<sha>` (`<YYYY-MM-DD>`)
Audited at: `<sha>` (`<YYYY-MM-DD>`) — commits since generation: `<n>` (`git rev-list --count <gen-sha>..HEAD`)
Files changed under materialized subtrees: `<n>` (`git diff --stat <gen-sha>..HEAD -- <subtree>...`)

## Sampling

- Sample 20 claims spread across root + child `AGENTS.md` (≥ 3 per child doc).
- Prefer checkable claims: entrypoints, owned tables, flows, contracts, invariants.
- Verify each against **current code**, not against `reconstruction/`.

## Claims

| # | Doc | Section | Claim (verbatim / short) | Status | Evidence now | Notes |
|---|---|---|---|---|---|---|
| 1 | `AGENTS.md` | Main Spine | `<claim>` | Valid / Stale / Wrong-at-birth / Unverifiable | `<path>#<symbol>` | |
| 2 | `<subtree>/AGENTS.md` | Owned Data | `<claim>` | | | |
| … | | | | | | |

Status meaning:

- **Valid** — still true.
- **Stale** — was true at generation, code changed since.
- **Wrong-at-birth** — false already at generation sha (overclaim / false certainty).
- **Unverifiable** — too vague to check (counts against doc quality).

## Result

| Metric | Value |
|---|---|
| Valid | `<n>/20` |
| Stale rate | `<stale / 20>` |
| Wrong-at-birth rate | `<wrong / 20>` |
| Unverifiable rate | `<unverifiable / 20>` |
| Stale per 100 commits | `<stale_rate / commits * 100>` |

## Verdict

- Stale rate ≤ 10% and wrong-at-birth = 0 → maintenance cost acceptable.
- Stale rate > 25% or any wrong-at-birth on weight 4–5 area → AGENTS.md actively harmful without refresh hook; require `impact`/`gap` refresh or demote Stage J.
- Unverifiable > 25% → child template too vague; tighten to evidence anchors only.
