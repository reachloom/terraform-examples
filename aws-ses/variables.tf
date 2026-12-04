variable "name" {
  description = "Prefix for the names of the created resources"
  type        = string
  default     = "reachloom"
}

variable "aws_region" {
  description = "Region of your SES identity. SES must be able to receive email there."
  type        = string
}

variable "mailbox_address" {
  description = "Address Reachloom sends from, for example hello@mail.example.com. SES receives all mail for the domain of this address."
  type        = string
}

variable "route53_zone_id" {
  description = "Route 53 zone of the domain, to create the MX record. Empty means you add the record yourself."
  type        = string
  default     = ""
}

variable "rule_set_name" {
  description = "Your active SES receipt rule set, to add the rule to. Empty creates a set and makes it active, which turns off any other set in the region."
  type        = string
  default     = ""
}

variable "mail_retention_days" {
  description = "Days a received email stays in the bucket"
  type        = number
  default     = 14
}

variable "reachloom_webhook_url" {
  description = "Webhook address of the mailbox, from Settings > Mailbox in Reachloom"
  type        = string
}

variable "reachloom_secret" {
  description = "Signing secret of the webhook, starts with whsec_ (shown once)"
  type        = string
  sensitive   = true

  validation {
    condition     = startswith(var.reachloom_secret, "whsec_")
    error_message = "reachloom_secret must start with whsec_."
  }
}

variable "configuration_set_name" {
  description = "Existing SES configuration set to add the event destination to. Empty creates one, see the README."
  type        = string
  default     = ""
}

variable "smtp_user_name" {
  description = "IAM user name of the SMTP credentials you gave Reachloom. Only events of mail sent by this user go to Reachloom. Empty sends the events of all mail that uses the configuration set."
  type        = string
  default     = ""
}
