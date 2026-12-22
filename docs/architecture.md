# Architecture

```mermaid
flowchart LR
  visitor[Browser] -->|HTTPS| cf[CloudFront<br/>security headers, PriceClass_100]
  cf -->|SigV4 via Origin Access Control| s3[(S3 bucket<br/>private, versioned)]
  cf -->|/api/* SigV4 via OAC, no cache| fn[Lambda function URL<br/>auth AWS_IAM]
  fn -->|UpdateItem ADD| ddb[(DynamoDB<br/>on-demand)]
  r53[Route 53 A/AAAA alias] -.-> cf
  acm[ACM certificate<br/>us-east-1] -.-> cf
```

## Static site

- Astro builds `src/` into plain HTML and one CSS file in `dist/`. The one
  client script is the visit counter, in its own file because the Content-Security-Policy
  allows `script-src 'self'` and no inline scripts.
- `dist/` is copied to a private S3 bucket. All four public access blocks are on and
  ACLs are disabled, so the only reader is CloudFront.
- CloudFront signs each origin request with Origin Access Control. The bucket policy
  allows `s3:GetObject` for the `cloudfront.amazonaws.com` principal only when
  `AWS:SourceArn` is this distribution, and denies any non-TLS request.
- A response headers policy adds a strict Content-Security-Policy, HSTS,
  `X-Content-Type-Options`, `X-Frame-Options: DENY` and a referrer policy.
- S3 answers 403 for missing keys because CloudFront cannot list the bucket; the
  distribution maps that to `/404.html` with a 404 status.

## Visitor counter

- `lambdas/counter/handler.py` answers `GET /api/visits` (read) and
  `POST /api/visits` (count one visit). It runs on Python 3.12, arm64, 128 MB.
- The function URL uses `AWS_IAM` auth and CloudFront signs requests to it with a
  second Origin Access Control, so the URL cannot be called directly. Resource
  policies allow only the `cloudfront.amazonaws.com` principal from this
  distribution, for both `lambda:InvokeFunctionUrl` and `lambda:InvokeFunction`.
- Because the API is on the site's own origin, the browser needs no CORS and the
  Content-Security-Policy keeps `connect-src 'self'`.
- OAC does not hash request bodies for Lambda origins. The page sends the SHA-256 of
  an empty body in `x-amz-content-sha256` on its POST, or the signature check fails.
- A visit is one `UpdateItem` with `ADD visits :one`. DynamoDB applies it atomically,
  so two visitors at the same moment both count. There is no read-then-write.
- The page widget (`src/components/VisitCounter.astro`) counts the first view per
  browser session (`sessionStorage`) and only reads the total on reloads. If the
  call fails the footer leaves the number out.
- The role can call `GetItem` and `UpdateItem` on this one table and write to its own
  log group (14-day retention). Nothing else.
- `/api/*` uses the CachingDisabled policy and forwards all viewer headers except
  `Host`, since the function URL only answers to its own hostname.

## Cost receipt

- `lambdas/cost_receipt/handler.py` runs at 06:00 UTC on the 3rd of each month from
  an EventBridge Scheduler schedule. Cost Explorer can take up to a day to settle a
  month, and each API call costs $0.01.
- It asks Cost Explorer for last month's unblended cost of resources tagged
  `project=proofed-cv`, grouped by service, and writes `cost/last-month.json` to the
  site bucket. CloudFront serves it next to the page; the footer links to it.
- Lines under one cent are dropped. The total is summed from unrounded amounts and
  rounded once, so it does not drift from the sum of rounded lines.
- The role may call `ce:GetCostAndUsage` (Cost Explorer has no resource-level
  permissions) and `s3:PutObject` on that single key.
- The deploy job's `s3 sync --delete` excludes `cost/*`, or it would remove the
  receipt on every deploy.
- The tag filter only works after `project` is activated as a cost allocation tag in
  the Billing console. Until then the receipt shows $0.00.

## Custom domain

Optional. With `domain_name` empty the site is served on the `*.cloudfront.net`
hostname and Terraform plans no certificate or DNS. With a domain set it adds:

- an ACM certificate for the apex and `www`, created in us-east-1 because CloudFront
  only reads certificates from there;
- DNS validation records in the existing Route 53 hosted zone;
- A and AAAA alias records for both hostnames.

## Deploy

The `deploy` job in `.github/workflows/ci.yml` runs after the build job passes on a
push to `main`. It builds
with `PROOFS_CHECK=strict`, assumes the `github-deploy` role through GitHub's OIDC
provider (no stored keys), syncs `dist/` to the bucket and invalidates the
distribution. The role trusts only this repo's `production` environment, which has a
required reviewer. See ADR 0005.

## Rollback

The bucket is versioned and keeps old versions for 30 days. To undo a deploy, restore
the previous object versions and invalidate `/*` on the distribution.

## Testing without an AWS account

`terraform test` in `infra/` runs `plan` against a mocked AWS provider and asserts the
security settings above (private bucket, OAC signing, HTTPS redirect, certificate and
DNS only when a domain is set, signed and uncached API route). No credentials are
needed.

The Lambda is tested with moto, which fakes DynamoDB in-process. moto does not
serialise concurrent writes, so the concurrency property is tested by checking that a
visit makes exactly one `ADD` update and no read, rather than by racing threads.
