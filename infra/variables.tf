variable "project" {
  type    = string
  default = "proofed-cv"
}

variable "environment" {
  type    = string
  default = "dev"
  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be dev, staging or prod."
  }
}

variable "region" {
  type    = string
  default = "eu-west-2"
}

variable "domain_name" {
  type        = string
  default     = ""
  description = "Apex domain for the site, e.g. example.com. Leave empty to serve on the CloudFront domain with no certificate or DNS records."
}

variable "monthly_budget_usd" {
  type    = number
  default = 5
}

variable "alert_email" {
  type        = string
  description = "Where budget alerts go. Set in terraform.tfvars, which is git-ignored."
}
