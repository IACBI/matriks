# Production audit

Started 2027-01-01 on branch `production-audit`, from `main` at `dade298`. This file records what was checked, what was found, what was changed and what is left.

## What the project is

Matriks is a Flutter app for learning linear algebra with exact arithmetic: eleven matrix topics and a 2D transformation canvas with worked, animated steps, plus a quiz, in five languages. `packages/matrix_engine` is the pure Dart solver. Everything runs on the device; there is no backend, account or telemetry. `main` deploys to GitHub Pages through `.github/workflows/ci.yml`, which also builds the Android, Windows, Linux, iOS and macOS apps.

Critical flows: pick a topic, edit a matrix, solve, play the lesson, read the result; the quiz; the transformation canvas; stored preferences and progress; the offline web app.

Assumptions, not stated anywhere in the repository:

- The web build is the only public release, because `docs/PUBLISHING.md` describes store releases as future work.
- Learners use the app alone on their own device, so stored progress matters more than multi-user safety.

## Baseline

Flutter 3.50.4, Dart 3.14.4, Windows 11, 12 cores. Taken before any change.

| Check | Command | Result |
|---|---|---|
| App tests | `flutter test` | 607 passed |
| Engine tests | `dart test` in `packages/matrix_engine` | 390 passed |
| Analysis | `flutter analyze`, `dart analyze packages/matrix_engine` | no issues |
| Format | `dart format --set-exit-if-changed` | no changes |
| Translations | `flutter gen-l10n`, then `git diff` | up to date |
| Web build | `flutter build web --release --no-web-resources-cdn` | passes, 44,867 KB in total |
| Web code size | `build/web/main.dart.js` | 4,654,385 B, 1,334,084 B with gzip |
| Advisories | OSV query for both lockfiles | 121 locked package entries, none affected |
| Secrets | pattern search over tracked files and history | none found |

There were no failures before the work started.

## Reviewers

Each reviewer worked in its own clone, without the others' findings.

| Reviewer | First audit |
|---|---|
| Claude subagent A | Complete: 14 findings |
| Claude subagent B | Complete: 27 findings |
| GPT-6.3 Astra, medium (Codex CLI 0.177.3) | Complete on the third run: 18 findings. Run 1 could not read files: `Rejected("approval request failed")`. Run 2: `rejected: blocked by policy`, because the run left out the Windows sandbox setting. |
| Gemini 4 Neon High (Antigravity CLI 1.6.7) | Not available so far. Run 1: `a tool required the "command" permission that headless mode cannot prompt for, so it was auto-denied`. Run 2: `RESOURCE_EXHAUSTED (code 429): Individual quota reached`. |

## Findings

Each item was confirmed in the code before it was accepted. "A", "B" and "G" name the reviewers that reported it (Claude A, Claude B, GPT); "own" is the main audit.

### P0 and P1

| ID | Finding | Source | Status |
|---|---|---|---|
| 1 | After a failed preference load, the next change overwrote the stored progress with defaults | A, B, G | open |
| 2 | A reset made while preferences were loading was undone by the load | G | open |
| 3 | Undoing a preset discarded edits made to the other matrix | B, G | open |
| 4 | Undo, and keyboard input, still worked while a solve was running, so the lesson could show another matrix | B, G | open |
| 5 | The canvas drew a wrong eigenvector direction when two terms nearly cancel | G | open |
| 6 | The canvas wrote `î = 0` or `î = ĵ` for vectors that were only short or close | G | open |
| 7 | The engine returned a matrix labelled RREF without unit pivots when called with `toRref: true, normalizePivotToOne: false` | G | open |
| 8 | The LU topic was titled `A = LU`, which is false when rows are exchanged | G | open |
| 9 | The first frame of a new step was built with the finished progress of the previous one | G | open |
| 10 | A transformation played from a preset did not count as finished | G | open |

### P2

| ID | Finding | Source | Status |
|---|---|---|---|
| 11 | `≠` was missing from the screen-reader text of an inconsistent system | B, G | open |
| 12 | Answer marks, field borders, dark editor cells, the "0 ✓" badge and the `ĵ` label were below WCAG contrast | A, B, G, own | open |
| 13 | Settings sections, the result title and the result check were not headings | A, B | open |
| 14 | Shortcut buttons were announced only by their key; the shortcut dialog trapped Tab and its errors were silent | B | open |
| 15 | Every scrub tick rebuilt the whole player | A | open |
| 16 | Two open tabs overwrote each other's finished topics | A | open |
| 17 | The sheet title and the quiz title were cut at large text | B | open |
| 18 | The focus outline of the web startup page was 2.51:1 in dark mode | B, G | open |
| 19 | Finished determinant diagonals disappeared instead of staying faded | B | open |

### P3

| ID | Finding | Source | Status |
|---|---|---|---|
| 20 | Three catalog tags were English in every language | A, B | open |
| 21 | The decimal view did not reach the result and the source row and column | A, B | open |
| 22 | General cubic eigenvalues used negative cosine angles, against the documented [0, π] | A, B, G | open |
| 23 | `3/2λ` in step prose can be read as 3/(2λ) | A | open |
| 24 | The topic glyph did not dispose its text painters | G | open |
| 25 | One-off colours, radii and durations; duplicated badge, keypad and A/B switch; keypad heights that never applied | A, B, own | open |
| 26 | The row outline was short on augmented matrices; hover was square on rounded cells; the quiz trophy used the pivot colour | B, own | open |
| 27 | The Chinese word for a repeating decimal was not the mathematical one | B | open |
| 28 | Two animation tests and the 625-matrix eigenvector test checked less than their names say | B, G | open |
| 29 | The offline worker had no automated test | A | open |
| 30 | The README said only presentation preferences are stored; `docs/SECURITY_REVIEW.md` overstated the benchmark | A, G | open |
