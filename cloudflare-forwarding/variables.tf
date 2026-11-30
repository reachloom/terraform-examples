variable "zone_name" {
  description = "Cloudflare zone of your domain, for example example.com"
  type        = string
}

variable "mailbox_address" {
  description = "Address Reachloom sends from, for example hello@example.com"
  type        = string
}

variable "reachloom_address" {
  description = "Forwarding address of the mailbox, from Settings > Mailbox in Reachloom. Keep it private."
  type        = string
  sensitive   = true

  validation {
    condition     = can(regex("^in-[0-9a-f]{32}@", var.reachloom_address))
    error_message = "reachloom_address must be the address that starts with in-."
  }
}
