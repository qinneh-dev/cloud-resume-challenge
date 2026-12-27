variable "domain_name" {
  description = "Domain of the site, without www. Its Route 53 zone comes from bootstrap/account.yaml."
  type        = string
}

variable "aws_region" {
  description = "Region for everything except the certificate."
  type        = string
}

variable "alert_email" {
  description = "Address that gets the alarm emails."
  type        = string
}

variable "initial_visits" {
  description = "Visit count to start from. Only used when the table is first created."
  type        = number
  default     = 0
}
