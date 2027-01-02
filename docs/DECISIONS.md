# Decisions and accepted limits

Why the project is the way it is, where the code alone does not say. Dated audit reports are in the git history: `git log -- docs/PROJECT_REVIEW.md`.

## Mathematics

- **No value is rounded.** The app is used as an academic calculator, so results, the decimal view and the transformation screen are exact. Eigen analysis supports 2×2 and 3×3 only, where every root is written in closed form.
- **Large coefficients give long closed forms.** Radicands may keep square factors above 10⁵. This is still exact.
- **Unused engine members stay.** `Matrix.getCol`, `Matrix.transpose`, `Rational.toDisplayString` and the result types are public API of `matrix_engine`; removing one needs a version change.
- **`BigInt.gcd` was measured and rejected** for `Rational`: 10–25% faster on the VM, slower than Euclid's loop in JavaScript at 200 bits. `Rational` uses Lehmer's algorithm instead: on 5×5 fractional input that cut JavaScript solve times by a third to a half, and caching the LaTeX text as well brought them down to about a third.

## Playback and interface

- **One clock.** The visible animation advances a lesson, never a separate timer, so a slow device cannot skip a step.
- **Two row-operation hues.** Amber marks the row used and cyan the row that changes. A choice of accent colours was removed because it collided with them. Roles also carry text, since the hues have nearly equal luminance.
- **Wide matrices scroll on phones.** A 3×6 [A | I] does not fit at 320–411 px without making its values too small to read.
- **A 5×5 matrix shows three rows on a 360×640 phone.** Solve and the whole keypad stay on screen instead; before, all five rows showed but typing meant scrolling them away.
- **Keypad keys are 44 or 46 px high on phones,** depending on the room, at or above the project's 44 px minimum but under Android's 48 dp guideline. Beside the matrix on a wide screen they are 52 px.
- **Example matrices instead of the identity.** Topics open on a small worked example, because the identity's steps and eigenvalues teach little.
- **Turkish suffixes never follow a placeholder.** The suffix depends on how the number is read (1'i, 2'yi, 3'ü), so the sentence puts it on the next noun.
- **Search folds ı and i together** but not и and й, which are different letters.
- **Preferences that cannot be read are not overwritten.** They may hold progress. A change made meanwhile is kept in memory, Settings says that it is not saved, and the next change tries again.
- **Two open tabs merge their preferences one write at a time.** Each write reads the store first and adds only what changed, under a Web Lock that all tabs share. The tab keeps the lock for 100 ms after writing, because a browser can grant it to another tab before that tab sees the write. A browser without Web Locks writes unprotected, and two writes within the same few milliseconds can then lose one change.
- **Matrices and quiz answers are never saved.** Only preferences, the last topic and the finished topics are.
- **Android's cloud backup holds nothing,** because Settings says that preferences and progress stay on the device. A direct transfer to a new phone still carries them on Android 12 and newer. On Android 11 and older the same rule covers both, so there they do not move. iOS and macOS are not covered: their own backups include an app's preferences.

- **Chalkboard is a dark theme, not a third brightness.** The platform knows only light and dark, so choosing it sets the dark mode and its palette together. That also keeps older saved settings valid.
- **Bottom navigation labels shrink at large text** instead of wrapping or being cut. The icon and the screen-reader label do not change.
- **The decimal view leaves worked arithmetic in fractions.** A step that divides by 3 is easier to follow as `1/3` than as a repeating decimal; the values it produces are shown as decimals.

## Web and delivery

- **CanvasKit and all fonts ship with the site** (`--no-web-resources-cdn`, Roboto, `MatriksSymbols`, `MatriksCJK`). Only characters a learner types outside the subsets are fetched at runtime.
- **No style names Roboto.** It is bundled for the web, which has no system font and drew bold text by smearing one regular weight. Naming it would replace the system font on Android and Linux.
- **The Content Security Policy is added after the build,** by `tool/add_csp.mjs`, because `flutter run` cannot start under it.
- **Network first, cache on failure.** `web/offline_worker.js` always gives online visitors the latest deployment. A file not fetched on the last online visit can come from an older deployment when offline.
- **The base path comes from `configure-pages`**, so a rename or a custom domain needs no edit.
- **The site shares its origin** with the owner's other GitHub Pages projects. Accepted until it has its own domain; see [SECURITY.md](../SECURITY.md).
- **The web app solves on the UI thread:** about 0.2–0.7 s for a 3×3 of 15-digit fractions. The pending state is set but not painted during that time, because `compute()` has no other thread on the web.
- **The repository is public** because GitHub's free plan serves Pages only from public repositories.
- **No code of conduct.** With one maintainer it would promise an enforcement process that does not exist.

## Never verified

- A learner study, a physical phone, or a session with a real screen reader. Accessibility was checked through Flutter's guidelines and the Windows, Android and web accessibility trees.
- The iOS and macOS apps running. CI only compiles them, unsigned.
- GPU frame times on a low-end device. The benchmarks in `tool/` measure test pumps, not frames.
- Spanish, Russian and Chinese terminology by a native mathematician.
