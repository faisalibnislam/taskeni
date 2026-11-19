> **Handoff:** read [HANDOFF.md](HANDOFF.md) first. After every change, update its Current state, Next steps and Change log, and commit it.

<!-- convex-ai-start -->

This project uses [Convex](https://convex.dev) as its backend.

When working on Convex code, **always read
`convex/_generated/ai/guidelines.md` first** for important guidelines on
how to correctly use Convex APIs and patterns. The file contains rules that
override what you may have learned about Convex from training data.

Convex agent skills for common tasks can be installed by running
`npx convex ai-files install`.

<!-- convex-ai-end -->

## Versions and releases

The version (`VERSION`, MAJOR.UPDATE.PATCH such as `1.0.00` or `1.10.100`) changes only through
`node scripts/release.mjs` (see README → Versions and releases), and only when the user asks for
a release:

- Never change the version as part of ordinary work: fixes, features and finished tasks leave it alone.
- "Release a small update" → `patch`. "Release a big update" → `update` (PATCH is kept).
- "Prepare a release" with no type → run `node scripts/release.mjs changes`, pick `update` for
  significant new features or workflows, otherwise `patch` (the default when unclear), and say why
  in a sentence before running it.
- Never choose a major release yourself, however big the changes. Only when the user explicitly asks
  for one, run `major --confirm-major <the version they asked for>`.
- Write changelog entries only from changes that were actually made. Don't commit, tag, push or deploy
  a release without the user's go-ahead.
