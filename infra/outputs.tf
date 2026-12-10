output "bucket_name" {
  value = aws_s3_bucket.site.bucket
}

output "distribution_id" {
  description = "Used by the deploy job to invalidate the cache."
  value       = aws_cloudfront_distribution.site.id
}

output "site_url" {
  value = local.custom_domain ? "https://${var.domain_name}" : "https://${aws_cloudfront_distribution.site.domain_name}"
}
