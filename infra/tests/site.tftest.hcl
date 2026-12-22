# Runs `terraform plan` against a mocked AWS provider, so these checks need no
# account or credentials. They pin the security-relevant settings.

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "123456789012" }
  }
  mock_data "aws_iam_policy_document" {
    defaults = { json = "{}" }
  }
  mock_resource "aws_lambda_function_url" {
    defaults        = { function_url = "https://abc123.lambda-url.eu-west-2.on.aws/" }
    override_during = plan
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

  assert {
    condition = strcontains(
      one(one(aws_cloudfront_response_headers_policy.site.security_headers_config).content_security_policy).content_security_policy,
      "script-src 'self';",
    )
    error_message = "The visit counter needs its own script file allowed, and nothing inline."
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

run "counter_api_is_private_and_uncached" {
  command = plan

  assert {
    condition     = aws_lambda_function_url.counter.authorization_type == "AWS_IAM"
    error_message = "The function URL must only accept signed requests."
  }

  assert {
    condition     = aws_cloudfront_origin_access_control.counter.origin_access_control_origin_type == "lambda"
    error_message = "CloudFront must sign requests to the function URL."
  }

  assert {
    condition = alltrue([
      for permission in [aws_lambda_permission.cloudfront_url, aws_lambda_permission.cloudfront_invoke] :
      permission.principal == "cloudfront.amazonaws.com"
    ])
    error_message = "Only CloudFront may invoke the counter."
  }

  assert {
    condition = anytrue([
      for origin in aws_cloudfront_distribution.site.origin :
      origin.domain_name == "abc123.lambda-url.eu-west-2.on.aws"
    ])
    error_message = "The API origin must be the bare function URL hostname."
  }

  assert {
    condition = one([
      for behaviour in aws_cloudfront_distribution.site.ordered_cache_behavior :
      behaviour.cache_policy_id if behaviour.path_pattern == "/api/*"
    ]) == "4135ea2d-6df8-44a3-9df3-4b5a84be39ad"
    error_message = "/api/* must use the CachingDisabled policy."
  }

  assert {
    condition     = aws_dynamodb_table.visits.billing_mode == "PAY_PER_REQUEST"
    error_message = "The counter table must be on-demand."
  }
}

run "deploy_role_trusts_only_the_production_environment" {
  command = plan

  assert {
    condition = contains([
      for condition in data.aws_iam_policy_document.deploy_trust.statement[0].condition :
      condition.values[0] if condition.variable == "token.actions.githubusercontent.com:sub"
    ], "repo:sathya-ravins/proofed-cv:environment:production")
    error_message = "Only the production environment of this repo may assume the deploy role."
  }

  assert {
    condition     = aws_iam_role.deploy.max_session_duration == 3600
    error_message = "Deploy sessions should be short."
  }

  assert {
    condition     = length(aws_iam_openid_connect_provider.github) == 1
    error_message = "The GitHub OIDC provider is created by default."
  }

  assert {
    condition     = one(aws_iam_openid_connect_provider.github).client_id_list == toset(["sts.amazonaws.com"])
    error_message = "Tokens must be minted for STS only."
  }
}

run "existing_oidc_provider_is_reused" {
  command = plan

  variables {
    create_github_oidc_provider = false
  }

  assert {
    condition     = length(aws_iam_openid_connect_provider.github) == 0
    error_message = "No second provider should be planned when one already exists."
  }
}

run "cost_receipt_runs_monthly_and_writes_one_key" {
  command = plan

  override_resource {
    target          = aws_s3_bucket.site
    values          = { arn = "arn:aws:s3:::proofed-cv-test-site" }
    override_during = plan
  }

  assert {
    condition     = aws_scheduler_schedule.cost_receipt.schedule_expression == "cron(0 6 3 * ? *)"
    error_message = "The receipt runs once a month, after the previous month settles."
  }

  assert {
    condition = contains([
      for statement in data.aws_iam_policy_document.cost_receipt.statement :
      one(statement.resources) if statement.sid == "WriteReceiptOnly"
    ], "arn:aws:s3:::proofed-cv-test-site/cost/last-month.json")
    error_message = "The receipt Lambda may write only its own object."
  }

  assert {
    condition     = aws_lambda_function.cost_receipt.environment[0].variables["PROJECT_TAG"] == "proofed-cv"
    error_message = "Costs are filtered by the project tag."
  }
}
