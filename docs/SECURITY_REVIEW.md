# Security review

The current security state of Matriks, last checked on 2026-12-25. To report a vulnerability, see [SECURITY.md](../SECURITY.md). This is a review of source, configuration and known advisories, not a penetration test.

## Scope and method

Matriks calculates on the device. There is no backend, account, telemetry or remote data store, so server-side concerns (authorization, injection into a database, sessions) do not apply. What remains is the client, its dependencies, and the way it is built and published.

The last check covered:

- every locked pub package of the app and the engine, plus the Android Gradle and Kotlin plugins, against [OSV](https://osv.dev);
- the working tree and the complete Git history for credentials;
- the CI workflow and every pinned action SHA, resolved through the GitHub API;
- the repository settings, through the same API;
- a release web build in headless Chromium: first visit, offline start, failed files, a server error, an update, and a Content Security Policy;
- the Android, Windows, Linux, iOS and macOS shells, by reading them.

## Open findings

| Id | Severity | Finding | What closes it |
| --- | --- | --- | --- |
| SEC-01 | Medium | The owner's Android upload key is not part of the repository or CI. A build without `android/key.properties` is signed with the debug key and must not be distributed. | The owner creates the key and checks the certificate of the finished package; see [PUBLISHING.md](PUBLISHING.md). |
| SEC-02 | Low | The Windows executable has no Authenticode signature, so Windows cannot name its publisher. | A code-signing certificate, which the owner has to buy. |

No vulnerability in the application itself is known.

## Accepted risks

- **Shared origin.** `iacbi.github.io` also serves the owner's other projects. Their scripts can read Matriks' stored preferences and write to its offline cache, which is used only when the network or the server fails. No sensitive data is stored. A domain of its own removes this.
- **No Content Security Policy.** See below.
- **Kotlin Gradle plugin 2.4.0** has a moderate advisory, GHSA-r937-wjx7-w2jp: unsafe deserialization in the build cache, fixed in 2.4.20. It needs local access to the build machine and does not reach the app. 2.4.0 is the newest version Flutter 3.47.7 supports; it moves with the next Flutter upgrade.
- **Flutter 3.47.7** predates the certificate fix in 3.47.8 (GHSA-frr6-h895-5pxp). The native apps open no TLS connection of their own.
- **Runtime font requests.** On the web, a character outside the bundled fonts, typed by the learner, makes Flutter fetch a glyph from `fonts.gstatic.com`. Nothing else is requested from a third party.
- **Actions used by `flutter-action`.** It refers to `actions/cache` by tag, which the pin on `flutter-action` does not cover.

## Content Security Policy

GitHub Pages cannot send custom headers, so a policy could only be a `<meta>` tag. This one ran without a violation in Chromium, through a first visit, search, opening a topic, a reload under the offline worker and an offline start:

```
default-src 'none';
script-src 'self' 'wasm-unsafe-eval';
style-src 'self' 'unsafe-inline';
img-src 'self' data: blob:;
font-src 'self';
connect-src 'self' https://fonts.gstatic.com;
worker-src 'self';
manifest-src 'self';
base-uri 'self';
form-action 'none'
```

`'wasm-unsafe-eval'` is required for CanvasKit and `'unsafe-inline'` for the styles Flutter injects. The startup script in `web/index.html` was added after that run; it is inline and would need its SHA-256 hash in `script-src`.

It is not shipped. The app never turns input into HTML or script, so there is no known injection for it to stop, while a Flutter upgrade or an edit to the startup script could leave visitors with a page that does not start. It was not tested in Firefox or Safari. A browser smoke test in CI should come first. A `<meta>` policy cannot restrict framing either; the app has no account or sensitive action for a framing page to abuse.

## Protections in place

**Application**

- Matrix cells accept at most 32 characters and most operations at most 5×5, which bounds the exact arithmetic. `packages/matrix_engine/tool/adversarial_input_benchmark_test.dart` runs every solver on the largest inputs. The engine's own parser is not bounded, so it is no boundary for untrusted bulk input.
- Invalid input is rejected with an error for its cell and never replaced with zero.
- Formulas are built from numbers and authored text. `web/index.html` writes its messages with `textContent`.
- Only presentation preferences, the last topic and the finished topics are stored, never matrices or quiz answers.

**Platforms**

- The Android release manifest requests no permission. INTERNET appears only in the debug and profile manifests. Code and resource shrinking are on by Flutter's default.
- The macOS release build is sandboxed without network access. iOS has no transport security exception.
- `*.jks`, `*.keystore` and `key.properties` are git-ignored.

**Web**

- The site is HTTPS only, with `Strict-Transport-Security`. CanvasKit and the fonts come from the site itself.
- The offline worker handles only same-origin GET requests in its own scope and deletes only its own caches.

**Supply chain**

- CI resolves both lockfiles with `--enforce-lockfile`, and the Gradle wrapper checks the SHA-256 of its distribution.
- Every action the workflow names is pinned to a full commit SHA. Dependabot moves the pins.
- The workflow token is read-only and is not left on disk after checkout. Only the deploy job may write to Pages. No secret exists in the repository settings, and the workflow runs on `pull_request`, never `pull_request_target`.
- The deploy job uses the Actions cache. Only runs on `main` can write a cache it reads.

## Repository settings

| Setting | Value | Why |
| --- | --- | --- |
| Ruleset "Protect main" | No force push or deletion; changes need a pull request that passes `Analyze and test`, `Build apk`, `Build windows` and `Build linux`; no bypass | The owner is the only collaborator, so no approval is required. The iOS and macOS builds are not required checks. |
| `github-pages` environment | Deploys from `main` only | A branch or pull request cannot replace the live site. |
| Default workflow permissions | Read | Jobs ask for more when they need it. |
| `sha_pinning_required` | Off | It also applies to actions nested inside other actions. With it on, every job failed at "Set up job", because `flutter-action` uses `actions/cache` by tag. Turning it on needs a Flutter setup action that pins its own dependencies. |
| Secret scanning, push protection | On | |
| Secret scanning: non-provider patterns, validity checks | Off | Optional extras; the repository uses no secret. |
| Dependabot alerts and security updates | On | |
| Dependabot version updates | Actions and direct pub packages, weekly, no major versions | Gradle and transitive pub packages are left out to keep pull requests few. They are upgraded by hand. |
| Private vulnerability reporting | On | SECURITY.md sends reporters there. |

## Results of the last check

- **Dependencies:** no advisory for any locked pub package. The Kotlin plugin advisory above is the only one found.
- **Credentials:** no match in 125 commits or the tree for GitHub, AWS, Slack, Google, OpenAI, Anthropic, GitLab and Stripe token formats, JWTs, private-key headers and quoted credential assignments. No key, keystore or `.env` file was ever committed. A pattern scan cannot rule out every format, and binary files were not scanned.
- **Settings:** as listed above, with no open Dependabot or secret-scanning alert.

## Never checked

- Penetration testing, or a review by someone outside the project.
- The apps on physical devices, and tampering with a finished package.
- Native binaries inside packages, the Flutter engine, and Maven dependencies other than the two Gradle plugins.
- The web app's worst-case solving time on a low-end phone.
