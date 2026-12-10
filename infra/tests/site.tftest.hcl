# Runs `terraform plan` against a mocked AWS provider, so these checks need no
# account or credentials. They pin the security-relevant settings.

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "123456789012" }
  }
  mock_data "aws_iam_policy_document" {
    defaults = { json = "{}" }
  }
}

mock_provider "aws" {
  alias = "us_east_1"
}

variables {
  alert_email = "alerts@example.invalid"
}

run "bucket_is_private" {
  command = plan

  assert {
    condition = alltrue([
      aws_s3_bucket_public_access_block.site.block_public_acls,
      aws_s3_bucket_public_access_block.site.block_public_policy,
      aws_s3_bucket_public_access_block.site.ignore_public_acls,
      aws_s3_bucket_public_access_block.site.restrict_public_buckets,
    ])
    error_message = "All four public access blocks must be on."
  }

  assert {
    condition     = aws_s3_bucket_ownership_controls.site.rule[0].object_ownership == "BucketOwnerEnforced"
    error_message = "ACLs must be disabled."
  }

  assert {
    condition     = aws_s3_bucket_versioning.site.versioning_configuration[0].status == "Enabled"
    error_message = "Versioning is the rollback path and must stay on."
  }
}

run "cloudfront_uses_oac_and_https" {
  command = plan

  assert {
    condition     = aws_cloudfront_origin_access_control.site.signing_behavior == "always"
    error_message = "CloudFront must sign every request to the bucket."
  }

  assert {
    condition     = one(aws_cloudfront_distribution.site.default_cache_behavior).viewer_protocol_policy == "redirect-to-https"
    error_message = "Plain HTTP must redirect to HTTPS."
  }

  assert {
    condition     = one(aws_cloudfront_distribution.site.default_cache_behavior).allowed_methods == toset(["GET", "HEAD"])
    error_message = "A static site only needs GET and HEAD."
  }
}

run "no_domain_means_no_certificate_or_dns" {
  command = plan

  assert {
    condition     = length(aws_acm_certificate.site) == 0 && length(aws_route53_record.site) == 0
    error_message = "Without a domain, no certificate or DNS records should be planned."
  }

  assert {
    condition     = one(aws_cloudfront_distribution.site.viewer_certificate).cloudfront_default_certificate
    error_message = "Without a domain, the default CloudFront certificate is used."
  }
}

run "custom_domain_gets_certificate_and_alias_records" {
  command = plan

  variables {
    domain_name = "cv.example.com"
  }

  override_data {
    target = data.aws_route53_zone.site[0]
    values = { zone_id = "Z0000000000000000000" }
  }

  assert {
    condition     = aws_acm_certificate.site[0].domain_name == "cv.example.com"
    error_message = "The certificate must cover the apex domain."
  }

  assert {
    condition     = length(aws_route53_record.site) == 4
    error_message = "Apex and www each need an A and an AAAA alias."
  }

  assert {
    condition     = aws_cloudfront_distribution.site.aliases == toset(["cv.example.com", "www.cv.example.com"])
    error_message = "The distribution must answer on both hostnames."
  }
}
