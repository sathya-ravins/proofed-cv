# Cost receipt: on the 3rd of each month a Lambda reads last month's spend for
# resources tagged project=<project> from Cost Explorer and writes
# cost/last-month.json to the site bucket.
#
# Cost Explorer only filters by a tag once that tag is activated as a cost
# allocation tag in the Billing console. That is a one-off manual step (README).

data "archive_file" "cost_receipt" {
  type        = "zip"
  source_dir  = "${path.module}/../lambdas/cost_receipt"
  output_path = "${path.module}/.build/cost_receipt.zip"
  excludes    = ["__pycache__"]
}

resource "aws_iam_role" "cost_receipt" {
  name               = "${var.project}-${var.environment}-cost-receipt"
  assume_role_policy = data.aws_iam_policy_document.lambda_assume.json
}

# Same choice as the counter's log group (ADR 0003).
resource "aws_cloudwatch_log_group" "cost_receipt" { # nosemgrep: terraform.aws.security.aws-cloudwatch-log-group-unencrypted.aws-cloudwatch-log-group-unencrypted
  name              = "/aws/lambda/${var.project}-${var.environment}-cost-receipt"
  retention_in_days = 14
}

data "aws_iam_policy_document" "cost_receipt" {
  # Cost Explorer has no resource-level permissions; "*" is the only option.
  statement {
    sid       = "ReadCosts"
    actions   = ["ce:GetCostAndUsage"]
    resources = ["*"]
  }

  statement {
    sid       = "WriteReceiptOnly"
    actions   = ["s3:PutObject"]
    resources = ["${aws_s3_bucket.site.arn}/cost/last-month.json"]
  }

  statement {
    sid       = "OwnLogs"
    actions   = ["logs:CreateLogStream", "logs:PutLogEvents"]
    resources = ["${aws_cloudwatch_log_group.cost_receipt.arn}:*"]
  }
}

resource "aws_iam_role_policy" "cost_receipt" {
  name   = "cost-receipt"
  role   = aws_iam_role.cost_receipt.id
  policy = data.aws_iam_policy_document.cost_receipt.json
}

resource "aws_lambda_function" "cost_receipt" {
  function_name    = "${var.project}-${var.environment}-cost-receipt"
  role             = aws_iam_role.cost_receipt.arn
  runtime          = "python3.12"
  architectures    = ["arm64"]
  handler          = "handler.handler"
  filename         = data.archive_file.cost_receipt.output_path
  source_code_hash = data.archive_file.cost_receipt.output_base64sha256
  memory_size      = 128
  timeout          = 30

  # Bucket name and tag value are not secret, so the default key is enough (ADR 0003).
  environment { # nosemgrep: terraform.aws.security.aws-lambda-environment-unencrypted.aws-lambda-environment-unencrypted
    variables = {
      SITE_BUCKET = aws_s3_bucket.site.bucket
      PROJECT_TAG = var.project
    }
  }

  tracing_config {
    mode = "Active"
  }

  depends_on = [aws_cloudwatch_log_group.cost_receipt, aws_iam_role_policy.cost_receipt]
}

data "aws_iam_policy_document" "scheduler_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["scheduler.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [data.aws_caller_identity.current.account_id]
    }
  }
}

resource "aws_iam_role" "cost_receipt_scheduler" {
  name               = "${var.project}-${var.environment}-cost-receipt-scheduler"
  assume_role_policy = data.aws_iam_policy_document.scheduler_assume.json
}

data "aws_iam_policy_document" "cost_receipt_scheduler" {
  statement {
    actions   = ["lambda:InvokeFunction"]
    resources = [aws_lambda_function.cost_receipt.arn]
  }
}

resource "aws_iam_role_policy" "cost_receipt_scheduler" {
  name   = "invoke-cost-receipt"
  role   = aws_iam_role.cost_receipt_scheduler.id
  policy = data.aws_iam_policy_document.cost_receipt_scheduler.json
}

# 06:00 UTC on the 3rd: Cost Explorer can take up to 24 hours to settle a
# month's figures, and each call costs $0.01.
resource "aws_scheduler_schedule" "cost_receipt" {
  name                = "${var.project}-${var.environment}-cost-receipt"
  schedule_expression = "cron(0 6 3 * ? *)"

  flexible_time_window {
    mode = "OFF"
  }

  target {
    arn      = aws_lambda_function.cost_receipt.arn
    role_arn = aws_iam_role.cost_receipt_scheduler.arn

    retry_policy {
      maximum_retry_attempts = 2
    }
  }
}
