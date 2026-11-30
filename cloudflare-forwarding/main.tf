data "cloudflare_zone" "this" {
  filter = {
    name = var.zone_name
  }
}

# Cloudflare forwards only to addresses that confirmed. Creating this sends the confirmation email to Reachloom.
resource "cloudflare_email_routing_address" "reachloom" {
  account_id = data.cloudflare_zone.this.account.id
  email      = var.reachloom_address
}

resource "cloudflare_email_routing_rule" "reachloom" {
  zone_id = data.cloudflare_zone.this.zone_id
  name    = "Forward to Reachloom"
  enabled = true

  matchers = [{
    type  = "literal"
    field = "to"
    value = var.mailbox_address
  }]

  actions = [{
    type  = "forward"
    value = [cloudflare_email_routing_address.reachloom.email]
  }]
}
