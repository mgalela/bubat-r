# bubat-r verdict

Produce final coverage/readiness split.

## Intent

```text
bubat-r verdict [target-path] [for <area>]
```

## Output

Writes or updates:

```text
${BUBATR_HOME}/STAGES/I/13-readiness-verdict.md
```

Determine `${BUBATR_HOME}` — directory containing `bubat-r`.

## Rule

Coverage pass does not imply readiness pass.
If Stage I produced contradictions, summarize them directly in `13-readiness-verdict.md` instead of leaving them only in gap/drift artifacts.

- Recap existing artifacts only. Do not run tests, builds, probes or runtime checks: the artifacts were already produced with them.
- The file holds current readiness metrics only: verdicts, open blocker count, coverage table, open risks, safe-change areas.
- No history: rewrite the file, never append addenda. History stays in gap files, ADRs and git.

Example:

```text
Coverage Verdict: Pass
Readiness Verdict: Not Ready
Reason: unresolved RLS critical risk + build viability fail
```
