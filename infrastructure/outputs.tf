# The pipeline reads these to publish and check the site.
output "domain_name" {
  value = var.domain_name
}

output "site_bucket" {
  value = aws_s3_bucket.site.id
}

output "distribution_id" {
  value = aws_cloudfront_distribution.site.id
}
