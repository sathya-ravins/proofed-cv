# Everything here is created only when var.domain_name is set. The hosted zone
# itself is not managed: it is created when the domain is registered.

data "aws_route53_zone" "site" {
  count = local.custom_domain ? 1 : 0
  name  = var.domain_name
}

resource "aws_acm_certificate" "site" {
  count                     = local.custom_domain ? 1 : 0
  provider                  = aws.us_east_1
  domain_name               = var.domain_name
  subject_alternative_names = ["www.${var.domain_name}"]
  validation_method         = "DNS"

  lifecycle {
    create_before_destroy = true
  }
}

# Keyed by hostname, which is known at plan time; the validation record values
# only exist after the certificate is requested.
locals {
  validation_options = local.custom_domain ? {
    for option in aws_acm_certificate.site[0].domain_validation_options : option.domain_name => option
  } : {}
}

resource "aws_route53_record" "certificate_validation" {
  for_each = toset(local.aliases)

  zone_id         = data.aws_route53_zone.site[0].zone_id
  name            = local.validation_options[each.key].resource_record_name
  type            = local.validation_options[each.key].resource_record_type
  records         = [local.validation_options[each.key].resource_record_value]
  ttl             = 300
  allow_overwrite = true
}

resource "aws_acm_certificate_validation" "site" {
  count                   = local.custom_domain ? 1 : 0
  provider                = aws.us_east_1
  certificate_arn         = aws_acm_certificate.site[0].arn
  validation_record_fqdns = [for record in aws_route53_record.certificate_validation : record.fqdn]
}

resource "aws_route53_record" "site" {
  for_each = local.custom_domain ? toset(flatten([for name in local.aliases : ["${name}/A", "${name}/AAAA"]])) : toset([])

  zone_id = data.aws_route53_zone.site[0].zone_id
  name    = split("/", each.value)[0]
  type    = split("/", each.value)[1]

  alias {
    name                   = aws_cloudfront_distribution.site.domain_name
    zone_id                = aws_cloudfront_distribution.site.hosted_zone_id
    evaluate_target_health = false
  }
}
