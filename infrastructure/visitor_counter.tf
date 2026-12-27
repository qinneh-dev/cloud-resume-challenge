# Browser -> CloudFront -> API Gateway -> Lambda -> DynamoDB

resource "aws_dynamodb_table" "visitors" {
  name                        = "resume-visitors"
  billing_mode                = "PAY_PER_REQUEST"
  hash_key                    = "id"
  deletion_protection_enabled = true

  attribute {
    name = "id"
    type = "S"
  }

  point_in_time_recovery {
    enabled = true
  }
}

# Sets the starting number once. After that the real count belongs to the Lambda, so
# Terraform must not reset it.
resource "aws_dynamodb_table_item" "visits" {
  table_name = aws_dynamodb_table.visitors.name
  hash_key   = aws_dynamodb_table.visitors.hash_key

  item = jsonencode({
    id    = { S = "resume" }
    views = { N = tostring(var.initial_visits) }
  })

  lifecycle {
    ignore_changes = [item]
  }
}

data "archive_file" "lambda" {
  type        = "zip"
  source_file = "${path.module}/../backend/lambda_function.py"
  output_path = "${path.module}/lambda_function.zip"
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

# Two permissions: add to this table, write to this log.
data "aws_iam_policy_document" "lambda" {
  statement {
    actions   = ["dynamodb:UpdateItem"]
    resources = [aws_dynamodb_table.visitors.arn]
  }

  statement {
    actions   = ["logs:CreateLogStream", "logs:PutLogEvents"]
    resources = ["${aws_cloudwatch_log_group.lambda.arn}:*"]
  }
}

resource "aws_iam_role" "lambda" {
  name               = "resume-visitor-counter"
  assume_role_policy = data.aws_iam_policy_document.lambda_assume.json

  # The deploy role can only create roles that carry this limit (bootstrap/account.yaml).
  permissions_boundary = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:policy/github-resume-boundary"
}

resource "aws_iam_role_policy" "lambda" {
  name   = "visitor-counter"
  role   = aws_iam_role.lambda.id
  policy = data.aws_iam_policy_document.lambda.json
}

# Without this, Lambda would create the log group itself and keep logs forever.
resource "aws_cloudwatch_log_group" "lambda" {
  name              = "/aws/lambda/resume-visitor-counter"
  retention_in_days = 14
}

resource "aws_lambda_function" "visitors" {
  function_name    = "resume-visitor-counter"
  role             = aws_iam_role.lambda.arn
  runtime          = "python3.14"
  architectures    = ["arm64"]
  handler          = "lambda_function.lambda_handler"
  filename         = data.archive_file.lambda.output_path
  source_code_hash = data.archive_file.lambda.output_base64sha256
  timeout          = 5
  memory_size      = 256

  environment {
    variables = {
      TABLE_NAME = aws_dynamodb_table.visitors.name
    }
  }

  depends_on = [aws_cloudwatch_log_group.lambda, aws_iam_role_policy.lambda]
}

resource "aws_apigatewayv2_api" "visitors" {
  name          = "resume-visitors"
  protocol_type = "HTTP"
}

resource "aws_apigatewayv2_integration" "lambda" {
  api_id                 = aws_apigatewayv2_api.visitors.id
  integration_type       = "AWS_PROXY"
  integration_uri        = aws_lambda_function.visitors.invoke_arn
  payload_format_version = "2.0"
}

resource "aws_apigatewayv2_route" "count_visit" {
  api_id    = aws_apigatewayv2_api.visitors.id
  route_key = "POST /api/visitors"
  target    = "integrations/${aws_apigatewayv2_integration.lambda.id}"
}

# The rate limit caps what a flood of fake visits could cost.
resource "aws_apigatewayv2_stage" "default" {
  api_id      = aws_apigatewayv2_api.visitors.id
  name        = "$default"
  auto_deploy = true

  default_route_settings {
    throttling_rate_limit  = 5
    throttling_burst_limit = 10
  }
}

resource "aws_lambda_permission" "api" {
  statement_id  = "AllowApiGateway"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.visitors.function_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_apigatewayv2_api.visitors.execution_arn}/*/*/api/visitors"
}
