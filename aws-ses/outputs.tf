output "configuration_set_name" {
  description = "SES configuration set that publishes the delivery events"
  value       = local.configuration_set_name
}

output "dead_letter_queue_url" {
  description = "Events Reachloom did not accept end up here"
  value       = aws_sqs_queue.reachloom_dlq.url
}

output "mx_record" {
  description = "MX record the mail domain needs"
  value       = "${local.mail_domain} MX 10 inbound-smtp.${var.aws_region}.amazonaws.com"
}

output "mail_bucket" {
  description = "Received email is kept here"
  value       = aws_s3_bucket.mail.id
}
