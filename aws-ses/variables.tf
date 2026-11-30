variable "name" {
  description = "Prefix for the names of the created resources"
  type        = string
  default     = "reachloom"
}

variable "aws_region" {
  description = "Region of your SES identity"
  type        = string
}

variable "zone_name" {
  description = "Cloudflare zone of your domain, for example example.com"
  type        = string
}

variable "mailbox_address" {
  description = "Address Reachloom sends from, for example hello@example.com"
  type        = string
}

variable "forward_to" {
  description = "Inbox that gets a copy of every email to mailbox_address. Must be a verified Email Routing destination."
  type        = string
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
