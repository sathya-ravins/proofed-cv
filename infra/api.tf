# Visitor counter: DynamoDB table, Lambda with a function URL, and the IAM it
# needs. CloudFront routes /api/* to the function URL (see site.tf).

# AWS owned key rather than a CMK: the table holds one public number (ADR 0003).
resource "aws_dynamodb_table" "visits" { # nosemgrep: terraform.aws.security.aws-dynamodb-table-unencrypted.aws-dynamodb-table-unencrypted
  name         = "${var.project}-${var.environment}-visits"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "pk"

  attribute {
    name = "pk"
    type = "S"
  }

  point_in_time_recovery {
    enabled = true
  }

  server_side_encryption {
    enabled = true
  }
}

data "archive_file" "counter" {
  type        = "zip"
  source_dir  = "${path.module}/../lambdas/counter"
  output_path = "${path.module}/.build/counter.zip"
  excludes    = ["__pycache__"]
}

data "aws_iam_policy_document" "lambda_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "counter" {
  name               = "${var.project}-${var.environment}-counter"
  assume_role_policy = data.aws_iam_policy_document.lambda_assume.json
}

# Encrypted with the CloudWatch Logs service key; a CMK would need its own key
# policy for the logs service and costs more than the function (ADR 0003).
resource "aws_cloudwatch_log_group" "counter" { # nosemgrep: terraform.aws.security.aws-cloudwatch-log-group-unencrypted.aws-cloudwatch-log-group-unencrypted
  name              = "/aws/lambda/${var.project}-${var.environment}-counter"
  retention_in_days = 14
}

# Only the two table actions the handler calls, on this one table, and writes
# to its own log group. No managed policies.
data "aws_iam_policy_document" "counter" {
  statement {
    actions   = ["dynamodb:GetItem", "dynamodb:UpdateItem"]
    resources = [aws_dynamodb_table.visits.arn]
  }

  statement {
    actions   = ["logs:CreateLogStream", "logs:PutLogEvents"]
    resources = ["${aws_cloudwatch_log_group.counter.arn}:*"]
  }
}

resource "aws_iam_role_policy" "counter" {
  name   = "counter"
  role   = aws_iam_role.counter.id
  policy = data.aws_iam_policy_document.counter.json
}

# The only environment variable is the table name, so the default Lambda key is
# enough (ADR 0003).
resource "aws_lambda_function" "counter" {
  function_name    = "${var.project}-${var.environment}-counter"
  role             = aws_iam_role.counter.arn
  runtime          = "python3.12"
  architectures    = ["arm64"]
  handler          = "handler.handler"
  filename         = data.archive_file.counter.output_path
  source_code_hash = data.archive_file.counter.output_base64sha256
  memory_size      = 128
  timeout          = 3

  environment { # nosemgrep: terraform.aws.security.aws-lambda-environment-unencrypted.aws-lambda-environment-unencrypted
    variables = {
      TABLE_NAME = aws_dynamodb_table.visits.name
    }
  }

  tracing_config {
    mode = "Active"
  }

  depends_on = [aws_cloudwatch_log_group.counter, aws_iam_role_policy.counter]
}

# AWS_IAM auth: the URL rejects anything not signed by CloudFront's OAC.
resource "aws_lambda_function_url" "counter" {
  function_name      = aws_lambda_function.counter.function_name
  authorization_type = "AWS_IAM"
}

# CloudFront OAC needs both permissions since AWS changed function URL auth in 2025.
resource "aws_lambda_permission" "cloudfront_url" {
  statement_id  = "AllowCloudFrontInvokeUrl"
  action        = "lambda:InvokeFunctionUrl"
  function_name = aws_lambda_function.counter.function_name
  principal     = "cloudfront.amazonaws.com"
  source_arn    = aws_cloudfront_distribution.site.arn
}

resource "aws_lambda_permission" "cloudfront_invoke" {
  statement_id  = "AllowCloudFrontInvoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.counter.function_name
  principal     = "cloudfront.amazonaws.com"
  source_arn    = aws_cloudfront_distribution.site.arn
}

resource "aws_cloudfront_origin_access_control" "counter" {
  name                              = "${var.project}-${var.environment}-counter"
  origin_access_control_origin_type = "lambda"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}
