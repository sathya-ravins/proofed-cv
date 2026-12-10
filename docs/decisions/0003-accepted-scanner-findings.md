# 3. Two trivy findings accepted for the static site

Date: 2026-12-10

## Status

Accepted

## Context

`trivy fs --scanners misconfig` reports two HIGH findings on `infra/site.tf`:

- AWS-0011: the CloudFront distribution has no WAF.
- AWS-0132: the bucket uses SSE-S3 instead of a customer managed KMS key.

The project budget is $5 a month (`infra/budget.tf`).

## Decision

Both are suppressed inline with `#trivy:ignore`, next to a comment giving the reason.

- WAF: the site is static HTML and CSS. It has no forms, logins or query handling for
  a rule set to protect. An AWS WAF web ACL costs $5 a month before any rules or
  requests, which is the entire budget. CloudFront's built-in DDoS protection
  (AWS Shield Standard) still applies.
- CMK: every object in the bucket is published on the site, so the key protects
  nothing that is not already public. A CMK costs $1 a month plus request charges, and
  the key policy would have to grant the CloudFront service principal decrypt rights.
  Server-side encryption with S3 managed keys stays on.

## Consequences

- The visitor counter API (milestone 3) does accept requests. If it is ever abused,
  a rate-based WAF rule on that path is the first thing to revisit.
- Suppressions sit beside the resource, so removing the reason means removing the
  comment in the same diff.
