# 3. Scanner findings accepted for the static site

Date: 2026-12-10

## Status

Accepted

## Context

`trivy fs --scanners misconfig` reports two HIGH findings on `infra/site.tf`:

- AWS-0011: the CloudFront distribution has no WAF.
- AWS-0132: the bucket uses SSE-S3 instead of a customer managed KMS key.

Semgrep (`p/default`) reports `aws-insecure-cloudfront-distribution-tls-version` because
`minimum_protocol_version` is `TLSv1` when no custom domain is set.

For the visitor counter (milestone 3), Semgrep also reports
`aws-dynamodb-table-unencrypted`, `aws-cloudwatch-log-group-unencrypted` and
`aws-lambda-environment-unencrypted`: all three use AWS managed encryption rather than a customer managed KMS key.

The project budget is $5 a month (`infra/budget.tf`).

## Decision

Each is suppressed inline (`#trivy:ignore`, `# nosemgrep`) next to a comment giving
the reason.

- WAF: the site is static HTML and CSS. It has no forms, logins or query handling for
  a rule set to protect. An AWS WAF web ACL costs $5 a month before any rules or
  requests, which is the entire budget. CloudFront's built-in DDoS protection
  (AWS Shield Standard) still applies.
- CMK: every object in the bucket is published on the site, so the key protects
  nothing that is not already public. A CMK costs $1 a month plus request charges, and
  the key policy would have to grant the CloudFront service principal decrypt rights.
  Server-side encryption with S3 managed keys stays on.
- TLS version: with `cloudfront_default_certificate = true` the API only accepts
  `TLSv1`, and the policy actually served on `*.cloudfront.net` is set by AWS. Once
  `domain_name` is set the distribution uses the ACM certificate with
  `TLSv1.2_2021`, so the suppression only covers the no-domain case.

- Counter table and log group: both are encrypted at rest with AWS managed keys. The
  table holds one number that the site shows to every visitor. The logs hold request
  metadata for 14 days. A CMK for each would cost $2 a month, more than the
  function and table together at this traffic, and the log group's key would need a
  policy granting the CloudWatch Logs service principal. The Lambda's only
  environment variable is the table name, which is not secret.

## Consequences

- The visitor counter API (milestone 3) does accept requests. If it is ever abused,
  a rate-based WAF rule on that path is the first thing to revisit.
- Suppressions sit beside the resource, so removing the reason means removing the
  comment in the same diff.
