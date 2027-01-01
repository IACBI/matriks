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

| Reviewer | First audit | Round 1: the full diff | Round 2: the fixes | Round 3: the last fixes |
|---|---|---|---|---|
| Claude subagent A | Complete: 14 findings | Complete: 11 findings | Complete: 4 findings | Complete: 1 finding |
| Claude subagent B | Complete: 27 findings | Complete: 11 findings | not run | not run |
| GPT-6.3 Astra, medium (Codex CLI 0.177.3) | Complete on the third run: 18 findings. Run 1 could not read files: `Rejected("approval request failed")`. Run 2: `rejected: blocked by policy`, because the run left out the Windows sandbox setting. | Complete: 14 findings | Complete: 4 findings | Complete: 4 findings |
| Gemini 4 Neon High (Antigravity CLI 1.6.7) | Complete on the third run: 12 findings, 2 of them partly rejected. It could only read files, so it did not list every test. Run 1: `a tool required the "command" permission that headless mode cannot prompt for, so it was auto-denied`. Run 2: `RESOURCE_EXHAUSTED (code 429): Individual quota reached`. | Failed: `RESOURCE_EXHAUSTED (code 429): Individual quota reached. Please upgrade your subscription to increase your limits. Resets in 40h13m29s.` | not possible | not possible |

## Findings

Each item was confirmed in the code before it was accepted. "A", "B", "G" and "N" name the reviewers that reported it (Claude A, Claude B, GPT, Gemini Neon); "own" is the main audit.

### P0 and P1

| ID | Finding | Source | Status |
|---|---|---|---|
| 1 | After a failed preference load, the next change overwrote the stored progress with defaults | A, B, G | fixed in two steps; see R1 |
| 2 | A reset made while preferences were loading was undone by the load | G | fixed |
| 3 | Undoing a preset discarded edits made to the other matrix | B, G | fixed; see R3 |
| 4 | Undo, and keyboard input, still worked while a solve was running, so the lesson could show another matrix | B, G | fixed; see R3 |
| 5 | The canvas drew a wrong eigenvector direction when two terms nearly cancel | G | fixed; see R4 |
| 6 | The canvas wrote `î = 0` or `î = ĵ` for vectors that were only short or close | G | fixed; see R4 |
| 7 | The engine returned a matrix labelled RREF without unit pivots when called with `toRref: true, normalizePivotToOne: false` | G | fixed |
| 8 | The LU topic was titled `A = LU`, which is false when rows are exchanged | G | fixed |
| 9 | The first frame of a new step was built with the finished progress of the previous one | G | fixed |
| 10 | A transformation played from a preset did not count as finished | G | fixed |

### P2

| ID | Finding | Source | Status |
|---|---|---|---|
| 11 | `≠` was missing from the screen-reader text of an inconsistent system | B, G, N | fixed |
| 12 | Answer marks, field borders, dark editor cells, the "0 ✓" badge and the `ĵ` label were below WCAG contrast | A, B, G, N, own | fixed; see R5 |
| 13 | Settings sections, the result title and the result check were not headings | A, B | fixed |
| 14 | Shortcut buttons were announced only by their key; the shortcut dialog trapped Tab and its errors were silent | B, N | fixed |
| 15 | Every scrub tick rebuilt the whole player | A | fixed |
| 16 | Two open tabs overwrote each other's finished topics | A | fixed; see R1 |
| 17 | The sheet title and the quiz title were cut at large text | B | fixed |
| 18 | The focus outline of the web startup page was 2.51:1 in dark mode | B, G, N | fixed |
| 19 | Finished determinant diagonals disappeared instead of staying faded | B | fixed; see R5 |

### P3

| ID | Finding | Source | Status |
|---|---|---|---|
| 20 | Three catalog tags were English in every language | A, B | fixed |
| 21 | The decimal view did not reach the result and the source row and column | A, B, N | fixed; see R6 |
| 22 | General cubic eigenvalues used negative cosine angles, against the documented [0, π] | A, B, G, N | fixed |
| 23 | `3/2λ` in step prose can be read as 3/(2λ) | A | fixed; see R6 |
| 24 | The topic glyph did not dispose its text painters | G, N | fixed |
| 25 | One-off colours, radii and durations; duplicated badge, keypad and A/B switch; keypad heights that never applied | A, B, own | fixed |
| 26 | The row outline was short on augmented matrices; hover was square on rounded cells; the quiz trophy used the pivot colour | B, own | fixed |
| 27 | The Chinese word for a repeating decimal was not the mathematical one | B | fixed in the follow-up |
| 28 | Two animation tests and the 625-matrix eigenvector test checked less than their names say | B, G | fixed; see R7 |
| 29 | The offline worker had no automated test | A | fixed |
| 30 | The README said only presentation preferences are stored; `docs/SECURITY_REVIEW.md` overstated the benchmark | A, G | fixed |

### Found by Gemini's audit, which finished last

| ID | Severity | Finding | Status |
|---|---|---|---|
| 31 | P1 | Scrubbing a 2×2 adjugate step back to its start kept the entries of the operation phase on screen | fixed |
| 32 | P2 | On desktop platforms and in desktop browsers Flutter shrinks controls: the play button was 40 px and, as the wider check then showed, chips and lesson buttons were 30 to 40 px, under the 44 px minimum | fixed in the theme; the guideline tests now also run as Windows |
| 33 | P2 | The default speed slider had no name for screen readers | fixed |
| 34 | P3 | The rank check computed every minor while the result was being built, about 35 ms for the largest input in a debug run | fixed: only the bordering minors, about 3 ms |
| 35 | P3 | "Watch again" did nothing on a lesson with one static step | fixed |
| 36 | P3 | The Windows runner used the engine on a font change without checking that it exists | fixed; not reproduced, as it needs a font change during startup or exit |

Two claims were rejected. Key presses on the speed slider are saved: `material_ui` 1.14.0 reports their end, and a test now covers it. The result screen already followed the decimal view after finding 21.

Findings 31 to 36 were fixed after the third review round, so tests and the main audit checked them, but no second reviewer.

### Found while reviewing the changes

The reviewers then read the whole diff, and twice more the fixes that followed (R8 to R11). Each item below was confirmed in the code, fixed, and given a test that fails on the previous commit.

| ID | Severity | Finding | Status |
|---|---|---|---|
| R1 | P0 | Stored progress could still be lost: after a second failed read, when two changes were queued after a failed read, and when two tabs changed different preferences. "Reset progress" kept topics finished in another tab | fixed: each write merges the current state with what the store holds, and a value that could not be read is never overwritten |
| R2 | P3 | Choosing Light in Settings forgot the chalkboard; a theme chosen during a slow load could be merged with the stored palette | fixed |
| R3 | P1–P3 | Undo discarded an edit in a row added since the preset; a second undo notice could appear during a solve; Back did not answer the keyboard during a solve; a 998×448 phone got the desktop keypad | fixed |
| R4 | P1–P3 | On the canvas, a coefficient such as `1.4142135623730952-√2` was drawn as zero; a rewound matrix lost its exact labels; a matrix with determinant 0 could be drawn as flipped; the input limit grew with every long entry | fixed |
| R5 | P2 | The ĵ label on the red unit square was 4.06:1; counted diagonals were 1.5–2.1:1; two outlines were 2.95:1 | fixed |
| R6 | P3 | Screen readers heard `√3/2i`; the decimal view converted half of a cosine form; cells were read as fractions in the decimal view | fixed |
| R7 | P3 | The 625-matrix test would pass with an empty eigenspace; two documents gave wrong key heights | fixed |
| R8 | P0–P1 | A reset was forgotten after a failed read; an unreadable value was overwritten when its backup failed; a lesson finished again after another tab's reset was not counted | fixed |
| R9 | P1 | Shortcuts changed in two tabs replaced each other, and one conflicting key discarded all of them | fixed: merged per action; a conflict moves only the action that lost its key |
| R10 | P1–P3 | Choosing the value already shown (an option, the language, a shortcut, the speed, the open tab) brought in another tab's value or moved "Continue" | fixed |
| R11 | P2–P3 | The background of the î and ĵ labels covered an arrow, and an arrow pointing down ran through its own label | fixed |

The fixes for round 3 and the follow-up below were then read by one more Claude subagent, which found only three stray spaces in Chinese sentences, since removed. Codex could not do it: `You've hit your usage limit`.

## Design direction

The matrix is the subject, so everything else is quiet: neutral surfaces, thin dividers, one action colour, and amber and cyan reserved for the row that is used and the row that changes.

What looked weak before: colours were chosen per widget by brightness, the dark theme was a recoloured light one, several outlines were too faint to see, the desktop editor kept phone-sized cells and a keypad cut off at its edges, labels that cannot be pressed looked like chips, and the first lesson competed with Continue for attention.

What changed:

- **Three palettes, each chosen on its own:** Light (ink on paper), Dark (blue-black) and Chalkboard (cream and coloured chalk on green). Every role colour is at least 4.5:1 on every surface of its theme, and a test checks it.
- **Shared tokens:** `MathColors` holds the role colours; no widget picks a colour by brightness any more. The duplicated badge, keypad and A/B switch are single components.
- **One filled button per screen.**
- **Desktop editor:** larger cells, and the keypad is a card beside the matrix.
- **States:** visible field outlines, dialogs with an edge in the dark themes, and a correct "not saved" message.

[DESIGN_SYSTEM.md](DESIGN_SYSTEM.md) holds the rules.

## Visual check

The release web build was captured in Chrome before and after: eight screens (catalog, editor, player, static steps, result, practice, transformations, settings) at 375, 768 and 1440 px, 48 images before and 72 after with the third theme. Eight further states (answered question, no search result, input error, more options, shortcut dialog, keyboard focus, playing lesson, menu) were captured at 375 and 1440 px in each theme, except the shortcut dialog, which the script only opened at 1440 px. The after images were taken again from the last code commit. The comparison led to the keypad card, its alignment with Solve, and the position of the ĵ label. The images are in the git-ignored `output/audit/`.

## Coverage

| Area | Coverage |
|---|---|
| `packages/matrix_engine` (solvers, rationals, number fields, tests) | reviewed |
| `lib/` (all features, core, startup), five ARB files | reviewed |
| `web/` and the offline worker | reviewed, and run in Chrome, Firefox and WebKit |
| CI, Dependabot, pubspec and lock files | reviewed |
| `android/`, `ios/`, `macos/`, `windows/`, `linux/` | partial: hand-edited files read; generated runner code skipped |
| `tool/` | reviewed; of the font and icon scripts only `build_cjk_font.py` was run |
| `test/` | partial: every file a change touched, and those named in findings |
| Generated localizations, fonts, icons, build output | skipped as generated or binary |
| Backend, database, authentication, background jobs | none exist |
| Physical phones, Safari, NVDA, Narrator, VoiceOver | not tested |
| Firefox, WebKit, TalkBack on an emulator | partial; see the follow-up |
| Spanish, Russian and Chinese wording by a native speaker | not checked |

## After the changes

Same machine and commands as the baseline, on the last code commit.

| Check | Before | After |
|---|---|---|
| App tests | 607 passed | 693 passed |
| Engine tests | 390 passed | 391 passed |
| Offline worker tests, `node --test tool/offline_worker_test.mjs` | none | 8 passed |
| Analysis, format, translations | clean | clean |
| Web build, total | 44,867 KB | 44,879 KB |
| `main.dart.js` | 4,654,385 B, 1,334,084 B with gzip | 4,666,996 B, 1,338,544 B with gzip |
| Windows release build | not run locally | passes |
| Advisories | none | none; the lock files did not change |
| Motion benchmark, median pump, three alternating runs | 1.5, 1.7 and 1.9 ms | 2.1, 2.2 and 2.1 ms |
| Motion benchmark, 95th percentile, same runs | 3.1, 4.2 and 4.1 ms | 5.2, 4.4 and 4.8 ms |
| Rank check on the largest input | about 35 ms | about 3 ms |
| Engine on the largest inputs, three runs each, same 39 cases | 398, 230 and 276 ms | 238, 274 and 253 ms |

The player may have become slightly slower: by about 0.4 ms per pump at the median, and 0.2 to 0.7 ms between single runs. A second comparison over six commits gave 1.6 to 2.0 ms for the old code and 2.0 to 2.2 ms for the new, with no single commit responsible. `flutter test tool/motion_benchmark_test.dart` measures debug pumps, not frame times on a device, and a frame at 60 Hz has 16.7 ms. The engine differences are within the variation between runs.

## Follow-up

The owner then asked for the open points to be settled where possible.

| Point | Result |
|---|---|
| Chinese wording | 黑板 and 循环节 are in, with a rebuilt `MatriksCJK` subset. The source is Noto Sans SC from `github.com/google/fonts` (OFL 1.1). |
| Spanish, Russian and Chinese | One AI reviewer per language compared all 405 strings with the English. 18, 37 and 30 strings were corrected, among them some that said something untrue, such as a whole row becoming zero instead of one entry. No native speaker has read them. |
| Android backup | Cloud backup is off. On an Android 16 emulator, the old release build restored the learner's theme after a reinstall and the new one restored nothing. |
| Dependabot | Watches the Gradle files too, without major versions. |
| Two tabs writing at once | A Web Lock orders the writes. Six simultaneous changes in two tabs: all kept in Chrome, Firefox and WebKit. With the lock removed, Chrome lost four of the six. |
| Firefox and Safari | Solving a lesson, the tabs, saving, reloading and opening offline work in Playwright's Firefox 153 and WebKit 26 builds on Windows. That Firefox needed its content sandbox turned off, and it crashed now and then after several page loads, also without the offline worker. Safari itself was not available. |
| Screen reader | TalkBack 16 on the Android emulator reads the lesson in order. Matrix entries are spoken with position, value and role ("Row 1, column 1, value 1, Pivot"), and a double tap activates the focused button. Only the first lesson was heard this way. |

The browser checks of the lock are not in the test suite: `flutter test --platform chrome` could not load even an empty test on this machine.

## Needs the owner

1. **Android signing and store release**, as described in [PUBLISHING.md](PUBLISHING.md).
2. **Checks by people:** a physical phone, Safari on a Mac or iPhone, daily use of a screen reader, and native speakers of Spanish, Russian and Chinese.
