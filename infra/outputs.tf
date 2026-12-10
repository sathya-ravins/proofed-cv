output "bucket_name" {
  value = aws_s3_bucket.site.bucket
}

output "distribution_id" {
  description = "Set as the DISTRIBUTION_ID repository variable; the deploy job invalidates it."
  value       = aws_cloudfront_distribution.site.id
}

output "site_url" {
  value = local.custom_domain ? "https://${var.domain_name}" : "https://${aws_cloudfront_distribution.site.domain_name}"
}

output "deploy_role_arn" {
  description = "Set as the AWS_DEPLOY_ROLE_ARN repository variable to switch on the deploy workflow."
  value       = aws_iam_role.deploy.arn
}

output "site_bucket_for_deploy" {
  description = "Set as the SITE_BUCKET repository variable."
  value       = aws_s3_bucket.site.bucket
}
