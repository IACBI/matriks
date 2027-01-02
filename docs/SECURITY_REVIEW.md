# Security review

The current security state of Matriks, last checked on 2027-01-02. To report a vulnerability, see [SECURITY.md](../SECURITY.md). This is a review of source, configuration and known advisories, not a penetration test.

## Scope and method

Matriks calculates on the device. There is no backend, account, telemetry or remote data store, so server-side concerns (authorization, injection into a database, sessions) do not apply. What remains is the client, its dependencies, and the way it is built and published.

The last check covered:

- every locked pub package of the app and the engine, the Android Gradle and Kotlin plugins, and the Maven libraries the Android release contains, against [OSV](https://osv.dev);
- the working tree and the complete Git history for credentials;
- the CI workflow, and that every action in it is pinned to a commit SHA;
- the repository settings, through the GitHub API;
- the release web build under its Content Security Policy in Chrome and in Playwright's Firefox and WebKit builds;
- the same build against hostile input, listed under [Attack scenarios](#attack-scenarios);
- the signature, permissions and contents of a release APK, and the first step of a lesson in it on an Android 16 emulator.

The Windows, Linux, iOS and macOS shells, each pinned SHA through the GitHub API, and the web app's behaviour on failed files, a server error and an update were last checked on 2026-12-25.

## Open findings

| Id | Severity | Finding | What closes it |
| --- | --- | --- | --- |
| SEC-01 | Medium | The owner's Android upload key is not part of the repository or CI. A build without `android/key.properties` is signed with the debug key and must not be distributed. Such a build ends with a warning. | The owner creates the key and checks the certificate of the finished package; see [PUBLISHING.md](PUBLISHING.md). |
| SEC-02 | Low | The Windows executable has no Authenticode signature, so Windows cannot name its publisher. | Publishing through the Microsoft Store, which signs the package itself, or a certificate; the options are in [PUBLISHING.md](PUBLISHING.md#microsoft-store). |

No vulnerability in the application itself is known.

## Accepted risks

- **Shared origin.** `iacbi.github.io` also serves the owner's other projects. Their scripts can read Matriks' stored preferences and write to its offline cache, which is used only when the network or the server fails. No sensitive data is stored. A domain of its own removes this.
- **Runtime font requests.** On the web, Flutter fetches a font from `fonts.gstatic.com` for a character outside the bundled fonts, typed by the learner, and when a bundled font fails to load. Nothing else is requested from a third party, and the policy below allows no other host.
- **Actions used by `flutter-action`.** It refers to `actions/cache` by tag, which the pin on `flutter-action` does not cover.

## Content Security Policy

GitHub Pages cannot send custom headers, so the policy is a `<meta>` tag. `tool/add_csp.mjs` writes it into the release build:

```
default-src 'none';
script-src 'self' 'wasm-unsafe-eval' 'sha256-…';
style-src 'self' 'unsafe-inline';
img-src 'self' data: blob:;
font-src 'self';
connect-src 'self' https://fonts.gstatic.com;
worker-src 'self';
manifest-src 'self';
base-uri 'self';
form-action 'none'
```

- `'wasm-unsafe-eval'` is required for CanvasKit and `'unsafe-inline'` for the styles Flutter injects. The hash admits the startup script in `web/index.html`; the tool computes it from the built page, so it cannot go stale.
- The policy is not in `web/index.html` itself, because `flutter run` needs inline scripts and CanvasKit from a CDN.
- `tool/web_smoke_test.mjs` starts the finished build in Chrome. It fails when the app does not start, breaks the policy, contacts another host, lets an injected script, event handler or request through, or does not reopen offline. CI runs it on every pull request and again on the files about to be published, so a Flutter upgrade that the policy breaks cannot reach the live site.

The app never turns input into HTML or script, so the policy is a second line of defence. Limits: a `<meta>` policy cannot restrict framing, though the app has no account or sensitive action for a framing page to abuse. It also does not stop another project on the shared origin from replacing files in the offline cache. Safari itself was not available.

## Attack scenarios

Tried against the release web build on 2027-01-02. This is the project testing itself, not an independent penetration test.

| Scenario | Result |
| --- | --- |
| Inline script, `onerror` handler, script from another host and a request to another host, injected into the page | All blocked by the policy |
| The tabs, a lesson, and a search with Thai and Ethiopic letters, in Chrome, Firefox and WebKit | Works, no policy violation |
| HTML with an event handler typed into the search field, same browsers | Shown as plain text |
| Stored preferences replaced with broken text, the wrong types, HTML, `__proto__`, 50,000 nested brackets or 100,000 topic names | The app starts without an error; in Chrome only |

## Protections in place

**Application**

- Matrix cells accept at most 32 characters and most operations at most 5×5, which bounds the exact arithmetic. `packages/matrix_engine/tool/adversarial_input_benchmark_test.dart` runs every solver on the largest inputs, and eigen analysis on its largest supported size, 3×3. The engine's own parser is not bounded, so it is no boundary for untrusted bulk input.
- Invalid input is rejected with an error for its cell and never replaced with zero.
- Formulas are built from numbers and authored text. `web/index.html` writes its messages with `textContent`.
- Only presentation preferences, the last topic and the finished topics are stored, never matrices or quiz answers.

**Platforms**

- Android's cloud backup gets nothing: `backup_rules.xml` and `data_extraction_rules.xml` exclude every directory of the app.
- The Android release requests no permission from the user; its only entry is the private `DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION` that AndroidX declares for the app itself. INTERNET appears only in the debug and profile manifests. Code and resource shrinking are on by Flutter's default.
- The macOS release build is sandboxed without network access. iOS has no transport security exception.
- `*.jks`, `*.keystore` and `key.properties` are git-ignored.

**Web**

- A Content Security Policy, tested in CI before every deployment.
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
| Dependabot version updates | Actions, direct pub packages and the Android Gradle files, weekly; no major versions except for actions | Transitive pub packages are left out to keep pull requests few. They are upgraded by hand. |
| Private vulnerability reporting | On | SECURITY.md sends reporters there. |

## Results of the last check

- **Dependencies:** no advisory for the 96 locked pub packages, the two Gradle plugins (Android 9.5.3, Kotlin 2.5.0) or the 89 Maven libraries of the Android release.
- **Credentials:** no match in 234 commits or the tree for GitHub, AWS, Slack, Google, OpenAI, Anthropic, GitLab and Stripe token formats, JWTs, private-key headers and quoted credential assignments. No key, keystore or `.env` file was ever committed. A pattern scan cannot rule out every format, and binary files were not scanned.
- **Settings:** as listed above, with no open Dependabot or secret-scanning alert.

## Never checked

- Penetration testing, or a review by someone outside the project.
- The apps on physical devices, and tampering with a finished package.
- Native binaries inside packages, the Flutter engine, and the Maven dependencies of the build tools.
- The web app's worst-case solving time on a low-end phone.
