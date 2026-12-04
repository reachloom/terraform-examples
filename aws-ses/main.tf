# Reachloom incoming webhook for Amazon SES. Everything runs in your AWS account.
#
# Replies: SES receipt rule -> S3 -> Lambda -> Reachloom.
# Delivery notifications: SES configuration set -> SNS -> the same Lambda -> Reachloom.

data "aws_caller_identity" "current" {}

locals {
  configuration_set_name = var.configuration_set_name != "" ? var.configuration_set_name : aws_sesv2_configuration_set.reachloom[0].configuration_set_name

  account_id       = data.aws_caller_identity.current.account_id
  mail_domain      = split("@", var.mailbox_address)[1]
  rule_set_name    = var.rule_set_name != "" ? var.rule_set_name : aws_ses_receipt_rule_set.reachloom[0].rule_set_name
  receipt_rule     = "${var.name}-inbound"
  receipt_rule_arn = "arn:aws:ses:${var.aws_region}:${local.account_id}:receipt-rule-set/${local.rule_set_name}:receipt-rule/${local.receipt_rule}"
}

#############################################
# Replies
#############################################

resource "aws_s3_bucket" "mail" {
  bucket = "${var.name}-mail-${local.account_id}-${var.aws_region}"
}

resource "aws_s3_bucket_public_access_block" "mail" {
  bucket                  = aws_s3_bucket.mail.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_lifecycle_configuration" "mail" {
  bucket = aws_s3_bucket.mail.id

  rule {
    id     = "delete-old-mail"
    status = "Enabled"

    filter {}

    expiration {
      days = var.mail_retention_days
    }
  }
}

# Only the receipt rule below may write here.
resource "aws_s3_bucket_policy" "mail" {
  bucket = aws_s3_bucket.mail.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ses.amazonaws.com" }
      Action    = "s3:PutObject"
      Resource  = "${aws_s3_bucket.mail.arn}/*"
      Condition = {
        StringEquals = {
          "AWS:SourceAccount" = local.account_id
          "AWS:SourceArn"     = local.receipt_rule_arn
        }
      }
    }]
  })
}

resource "aws_lambda_permission" "mail" {
  statement_id   = "AllowS3Invoke"
  action         = "lambda:InvokeFunction"
  function_name  = aws_lambda_function.reachloom.function_name
  principal      = "s3.amazonaws.com"
  source_arn     = aws_s3_bucket.mail.arn
  source_account = local.account_id
}

resource "aws_s3_bucket_notification" "mail" {
  bucket = aws_s3_bucket.mail.id

  lambda_function {
    lambda_function_arn = aws_lambda_function.reachloom.arn
    events              = ["s3:ObjectCreated:*"]
  }

  depends_on = [aws_lambda_permission.mail]
}

# SES has one active rule set per region. These two are only created when you do not have one yet.
resource "aws_ses_receipt_rule_set" "reachloom" {
  count         = var.rule_set_name == "" ? 1 : 0
  rule_set_name = var.name
}

resource "aws_ses_active_receipt_rule_set" "reachloom" {
  count         = var.rule_set_name == "" ? 1 : 0
  rule_set_name = aws_ses_receipt_rule_set.reachloom[0].rule_set_name

  depends_on = [aws_ses_receipt_rule.reachloom]
}

resource "aws_ses_receipt_rule" "reachloom" {
  name          = local.receipt_rule
  rule_set_name = local.rule_set_name
  recipients    = [var.mailbox_address]
  enabled       = true
  scan_enabled  = true

  s3_action {
    bucket_name = aws_s3_bucket.mail.id
    position    = 1
  }

  # SES writes a test object when the rule is made, so the bucket must be ready first.
  depends_on = [aws_s3_bucket_policy.mail, aws_s3_bucket_notification.mail]
}

# Optional: the MX record, when the domain is in Route 53.
resource "aws_route53_record" "mx" {
  count   = var.route53_zone_id != "" ? 1 : 0
  zone_id = var.route53_zone_id
  name    = local.mail_domain
  type    = "MX"
  ttl     = 300
  records = ["10 inbound-smtp.${var.aws_region}.amazonaws.com"]

  # Mail starts to arrive with this record, so everything else comes first.
  depends_on = [aws_ses_receipt_rule.reachloom, aws_ses_active_receipt_rule_set.reachloom]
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

# Mail and events Reachloom did not accept after the Lambda retries.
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
      {
        Effect   = "Allow"
        Action   = "s3:GetObject"
        Resource = "${aws_s3_bucket.mail.arn}/*"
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
  timeout          = 60
  memory_size      = 256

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
