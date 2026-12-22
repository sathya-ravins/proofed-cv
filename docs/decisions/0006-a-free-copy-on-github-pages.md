# 6. A free copy on GitHub Pages

Date: 2026-12-22

## Status

Accepted

## Context

The AWS design needs an account, a budget and strict proofs. The CV itself is static
and useful now, and the repository is public, so GitHub Pages can host it for nothing.

## Decision

- A `pages` job in `ci.yml` builds with `DEPLOY_TARGET=pages` and publishes after the
  build job passes. It uses GitHub's own Pages actions, pinned by commit.
- That build leaves out the visit counter and the cost receipt. Both are Lambdas, and
  an empty counter or a dead link would be worse than nothing.
- It checks proofs in `online` mode, so a pending claim is published with its reason.
  Strict mode still guards the AWS deploy.

## Consequences

- GitHub Pages cannot set response headers, so this copy has no Content-Security-Policy.
  It also has no scripts, forms or cookies for one to protect.
- The two builds differ by one environment variable, so CI builds both on every push.
