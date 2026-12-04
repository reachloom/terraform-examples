# Reachloom incoming webhook for Amazon SES, with Cloudflare Email Routing for replies.
#
# Delivery notifications: SES configuration set -> SNS -> Lambda -> Reachloom.
# Replies: Cloudflare Email Routing -> Email Worker -> Reachloom (and your inbox).

locals {
  configuration_set_name = var.configuration_set_name != "" ? var.configuration_set_name : aws_sesv2_configuration_set.reachloom[0].configuration_set_name
}

data "cloudflare_zone" "this" {
  filter = {
    name = var.zone_name
  }
}

#############################################
# Delivery notifications
#############################################

resource "aws_sns_topic" "reachloom" {
  name = "${var.name}-events"
}

resource "aws_sesv2_configuration_set" "reachloom" {
  count                  = var.configuration_set_name == "" ? 1 : 0
  configuration_set_name = var.name
}

resource "aws_sesv2_configuration_set_event_destination" "reachloom" {
  configuration_set_name = local.configuration_set_name
  event_destination_name = "reachloom"

  event_destination {
    enabled              = true
    matching_event_types = ["DELIVERY", "BOUNCE", "COMPLAINT", "REJECT", "DELIVERY_DELAY"]

    sns_destination {
      topic_arn = aws_sns_topic.reachloom.arn
    }
  }
}

resource "aws_sns_topic_subscription" "reachloom" {
  topic_arn = aws_sns_topic.reachloom.arn
  protocol  = "lambda"
  endpoint  = aws_lambda_function.reachloom.arn

  # Skips events of other mail that uses the same configuration set.
  filter_policy_scope = var.smtp_user_name != "" ? "MessageBody" : null
  filter_policy = var.smtp_user_name != "" ? jsonencode({
    mail = {
      tags = {
        "ses:caller-identity" = [var.smtp_user_name]
      }
    }
  }) : null
}

# Events Reachloom did not accept after the Lambda retries.
resource "aws_sqs_queue" "reachloom_dlq" {
  name                      = "${var.name}-dlq"
  message_retention_seconds = 1209600 # 14 days
  sqs_managed_sse_enabled   = true
}

resource "aws_iam_role" "reachloom" {
  name = "${var.name}-lambda"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "lambda.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy" "reachloom" {
  name = "${var.name}-lambda"
  role = aws_iam_role.reachloom.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["logs:CreateLogStream", "logs:PutLogEvents"]
        Resource = "${aws_cloudwatch_log_group.reachloom.arn}:*"
      },
      {
        Effect   = "Allow"
        Action   = "sqs:SendMessage"
        Resource = aws_sqs_queue.reachloom_dlq.arn
      },
    ]
  })
}

resource "aws_cloudwatch_log_group" "reachloom" {
  name              = "/aws/lambda/${var.name}"
  retention_in_days = 30
}

# aws-ses-lambda.mjs is a copy of https://my.reachloom.app/integrations/aws-ses-lambda.mjs
data "archive_file" "reachloom" {
  type        = "zip"
  source_file = "${path.module}/aws-ses-lambda.mjs"
  output_path = "${path.module}/.terraform/reachloom-lambda.zip"
}

resource "aws_lambda_function" "reachloom" {
  function_name    = var.name
  role             = aws_iam_role.reachloom.arn
  runtime          = "nodejs22.x"
  handler          = "aws-ses-lambda.handler"
  filename         = data.archive_file.reachloom.output_path
  source_code_hash = data.archive_file.reachloom.output_base64sha256
  timeout          = 30

  dead_letter_config {
    target_arn = aws_sqs_queue.reachloom_dlq.arn
  }

  environment {
    variables = {
      REACHLOOM_WEBHOOK_URL = var.reachloom_webhook_url
      REACHLOOM_SECRET      = var.reachloom_secret
    }
  }

  depends_on = [aws_iam_role_policy.reachloom, aws_cloudwatch_log_group.reachloom]
}

resource "aws_lambda_permission" "reachloom" {
  statement_id  = "AllowSNSInvoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.reachloom.function_name
  principal     = "sns.amazonaws.com"
  source_arn    = aws_sns_topic.reachloom.arn
}

#############################################
# Replies
#############################################

resource "cloudflare_workers_script" "reachloom" {
  account_id         = data.cloudflare_zone.this.account.id
  script_name        = "${var.name}-email"
  content            = file("${path.module}/email-worker.js")
  main_module        = "email-worker.js"
  compatibility_date = "2026-11-01"

  bindings = [
    { name = "REACHLOOM_WEBHOOK_URL", type = "secret_text", text = var.reachloom_webhook_url },
    { name = "REACHLOOM_SECRET", type = "secret_text", text = var.reachloom_secret },
    { name = "FORWARD_TO", type = "plain_text", text = var.forward_to },
  ]

  observability = {
    enabled = true
  }
}

resource "cloudflare_email_routing_rule" "reachloom" {
  zone_id  = data.cloudflare_zone.this.zone_id
  name     = var.mailbox_address
  enabled  = true
  priority = 0

  matchers = [{
    type  = "literal"
    field = "to"
    value = var.mailbox_address
  }]

  actions = [{
    type  = "worker"
    value = [cloudflare_workers_script.reachloom.script_name]
  }]
}
