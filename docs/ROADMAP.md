# Roadmap

Open work only; nothing here is implemented. Finished items are in the git history.

## Before a store release

1. **Signing (owner).** Create the Android upload key named in `android/key.properties` and choose how Windows is signed: through the Microsoft Store, or with a certificate ([options](PUBLISHING.md#microsoft-store)). Done when the released artifacts verify against those identities.
2. **Real devices.** Run the main flows on an Android phone and with NVDA or Narrator and TalkBack. Record device, reader and findings.
3. **Performance on a low-end device.** Profile a 5×5 solve and a full multiplication lesson in a profile build. Optimize only what the numbers show.

## Learning

1. **Watch about five learners** find a topic, follow an elimination and fix an invalid fraction. This finds usability problems; it does not prove learning gains. Do it before retiming animations.
2. **Path context.** Give each topic on the learning path its prerequisite, its goal and a suggested next step, in all five languages.
3. **More practice kinds.** `QuizGenerator` covers the determinant, the elimination multiplier, a product entry and the 2×2 inverse. Add rank, linear systems and eigenvalues, each wrong option tied to a named misconception.

## If learners ask for it

- Pasting a matrix and sharing a worked result, with bounded size and explicit parse errors.
- A custom domain, which also separates the site from the owner's other projects.

## Not planned

A numerical eigensolver, a backend or accounts, analytics, an AI tutor, or an architecture rewrite.
