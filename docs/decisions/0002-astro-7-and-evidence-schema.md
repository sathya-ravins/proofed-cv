# 2. Astro 7 with an evidence field on every claim

Date: 2026-12-10

## Status

Accepted

## Context

The site is one page of text. It needs typed content, no client JavaScript, and a
way to attach proof to each CV line so a later build step can check it.

The project spec named Astro 5. `npm audit` on Astro 5.18.2 (the last 5.x release)
reported 11 advisories, including a critical RCE in AVIF image optimisation (fixed in
7.2.8) and several XSS fixes that only landed in 6.x and 7.x. Vitest 3 pulled in a
Tinypool version with a critical prototype-pollution advisory. The trivy gate in CI
fails on HIGH and CRITICAL, so these versions could not ship.

## Decision

- Astro 7.4.14, pinned exactly. 7.5.0 came out the day this was written, so it waits a
  couple of weeks for Dependabot to propose it.
- Vitest 5.1.2, ESLint 10 (a peer requirement of `eslint-plugin-astro` 3.2).
- One content collection, `entries`, loaded from Markdown with the content layer `glob`
  loader. Each entry has a list of claims; each claim has a list of evidence pointers
  (`commit`, `workflow-run`, `file`, `url`) rather than free-text links.
- Pointers are structured so the proof-links step can resolve them through the
  GitHub API instead of parsing URLs.

## Consequences

- A claim with no evidence still builds today. The proof-links milestone turns that
  into a build failure.
- Starting on a current major means no migration later, but fewer answers online
  for Astro 7 specifics than for 5.

## Update, 2026-12-22

Moved to Astro 7.5.1. In 7.4.14, any `<script>` in a component made `astro build` fail
with "Cannot find the built path for ...?astro&type=script", which kept the visit
counter on a branch. A one-page project reproduced it on 7.4.14 and builds on 7.5.

The page now has one client script. Astro inlines small scripts and the site's
Content-Security-Policy allows none, so the script would have been blocked once
deployed. `assetsInlineLimit: 0` keeps it in its own file and the policy allows
`script-src 'self'`.
