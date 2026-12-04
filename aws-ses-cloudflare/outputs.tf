output "configuration_set_name" {
  description = "SES configuration set that publishes the delivery events"
  value       = local.configuration_set_name
}

output "dead_letter_queue_url" {
  description = "Events Reachloom did not accept end up here"
  value       = aws_sqs_queue.reachloom_dlq.url
}
