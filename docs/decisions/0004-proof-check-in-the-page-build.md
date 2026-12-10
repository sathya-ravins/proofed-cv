# 4. Proof check runs inside the page build, in three modes

Date: 2026-12-10

## Status

Accepted

## Context

Every CV claim should point to something a reader can open: a commit, a CI run, a
file, or a URL. The build has to fail when a claim has nothing behind it, or when a
pointer is wrong (a mistyped SHA, a deleted file, a CI run that failed).

The site's own repo is private until it is reviewed, so unauthenticated GitHub API
calls return 404 for its commits and files. Unauthenticated calls are also limited to
60 an hour.

## Decision

- The check runs in `src/pages/index.astro` while Astro renders the page, on entries
  that already passed the content schema. A failure throws, which fails
  `astro build`. There is no second parser for the Markdown frontmatter and no
  separate script to forget to run.
- `PROOFS_CHECK` picks the mode:
  - `offline` (default, local dev): every claim needs evidence or a `pending` reason.
    No network.
  - `online` (CI on every push): also resolves each pointer through the GitHub API or
    an HTTP `HEAD`. A cited workflow run must have concluded `success`.
  - `strict` (deploy): as online, and `pending` claims are rejected.
- CI passes the workflow's `GITHUB_TOKEN` with `contents: read` and `actions: read`.
  It can read this repo while it is private, and raises the rate limit.
- Each distinct pointer is checked once per build, even when several claims cite it.

## Consequences

- A claim that is true but has no public proof yet (the MSc dissertation) is shown
  with its pending reason instead of being dropped or faked. A strict build will not
  deploy until it has evidence or is removed.
- Evidence in other private repos will fail the `online` check, because the workflow
  token only covers this repo. Those claims stay `pending` until the repos are public.
- Builds now depend on api.github.com being up. A GitHub outage fails CI with
  "GitHub API 5xx", which is distinct from "not found".
