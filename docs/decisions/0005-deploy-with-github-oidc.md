# 5. Deploy with GitHub OIDC, gated by a protected environment

Date: 2026-12-10

## Status

Accepted. Not yet applied: there is no AWS account.

## Context

The deploy job needs to write to the site bucket and invalidate CloudFront. Storing
an access key in GitHub secrets means a long-lived credential that has to be rotated
and can leak through a compromised workflow.

## Decision

- Terraform creates the GitHub OIDC identity provider (or reuses one, via
  `create_github_oidc_provider = false`) and a `github-deploy` role.
- The role's trust policy requires `aud = sts.amazonaws.com` and
  `sub = repo:sathya-ravins/proofed-cv:environment:production`. Only jobs running in
  the `production` environment of this repo can assume it; a branch, a fork or
  another repo cannot.
- The `production` environment gets a required reviewer in GitHub, so each deploy
  waits for a click.
- The role can list the bucket, put and delete objects in it, and create
  invalidations on this distribution. Lambda and infrastructure changes are applied
  with `terraform apply` by a person, not by this role.
- Deploy is a job in `ci.yml` that `needs` the build job and runs only for pushes to
  `main`. A first version used a separate workflow triggered by `workflow_run`;
  Semgrep flagged its checkout of `workflow_run.head_sha`, because the `branches`
  filter also matches a fork's pull request from a branch named `main`. Keeping
  deploy in the same workflow removes that pattern instead of guarding it.
- It builds with `PROOFS_CHECK=strict`, so a pending claim blocks the deploy.
- Hashed files under `_astro/` get a one-year immutable cache; HTML gets
  `max-age=0, must-revalidate`. The invalidation covers `/*`, which counts as one
  path against the 1,000 free invalidation paths a month.

## Consequences

- The workflow is skipped until the `AWS_DEPLOY_ROLE_ARN` repository variable exists,
  so CI stays green with no account.
- Strict mode means the current content cannot deploy: the MSc claim is pending.
  That is the intended behaviour, not a bug.
- Rollback is manual: restore previous object versions in the versioned bucket and
  invalidate again (see docs/architecture.md).
