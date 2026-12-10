# Architecture

```mermaid
flowchart LR
  visitor[Browser] -->|HTTPS| cf[CloudFront<br/>security headers, PriceClass_100]
  cf -->|SigV4 via Origin Access Control| s3[(S3 bucket<br/>private, versioned)]
  r53[Route 53 A/AAAA alias] -.-> cf
  acm[ACM certificate<br/>us-east-1] -.-> cf
```

## Static site

- Astro builds `src/` into plain HTML and one CSS file in `dist/`. There is no client
  JavaScript on the CV page.
- `dist/` is copied to a private S3 bucket. All four public access blocks are on and
  ACLs are disabled, so the only reader is CloudFront.
- CloudFront signs each origin request with Origin Access Control. The bucket policy
  allows `s3:GetObject` for the `cloudfront.amazonaws.com` principal only when
  `AWS:SourceArn` is this distribution, and denies any non-TLS request.
- A response headers policy adds a strict Content-Security-Policy, HSTS,
  `X-Content-Type-Options`, `X-Frame-Options: DENY` and a referrer policy.
- S3 answers 403 for missing keys because CloudFront cannot list the bucket; the
  distribution maps that to `/404.html` with a 404 status.

## Custom domain

Optional. With `domain_name` empty the site is served on the `*.cloudfront.net`
hostname and Terraform plans no certificate or DNS. With a domain set it adds:

- an ACM certificate for the apex and `www`, created in us-east-1 because CloudFront
  only reads certificates from there;
- DNS validation records in the existing Route 53 hosted zone;
- A and AAAA alias records for both hostnames.

## Rollback

The bucket is versioned and keeps old versions for 30 days. To undo a deploy, restore
the previous object versions and invalidate `/*` on the distribution.

## Testing without an AWS account

`terraform test` in `infra/` runs `plan` against a mocked AWS provider and asserts the
security settings above (private bucket, OAC signing, HTTPS redirect, certificate and
DNS only when a domain is set). No credentials are needed.
