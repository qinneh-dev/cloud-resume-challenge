resource "aws_sns_topic" "alerts" {
  name = "resume-alerts"
}

# AWS sends a confirmation email first. No alerts arrive until its link is clicked.
resource "aws_sns_topic_subscription" "email" {
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email
}

locals {
  alarms = {
    counter-errors = {
      description = "The visitor counter Lambda failed."
      namespace   = "AWS/Lambda"
      metric      = "Errors"
      dimensions  = { FunctionName = aws_lambda_function.visitors.function_name }
      period      = 300
      threshold   = 1
    }
    api-errors = {
      description = "The API returned server errors (5xx)."
      namespace   = "AWS/ApiGateway"
      metric      = "5xx"
      dimensions  = { ApiId = aws_apigatewayv2_api.visitors.id }
      period      = 300
      threshold   = 1
    }
    unusual-traffic = {
      description = "More than 1,000 counted visits in an hour. Probably a bot."
      namespace   = "AWS/ApiGateway"
      metric      = "Count"
      dimensions  = { ApiId = aws_apigatewayv2_api.visitors.id }
      period      = 3600
      threshold   = 1000
    }
  }
}

resource "aws_cloudwatch_metric_alarm" "this" {
  for_each = local.alarms

  alarm_name          = "resume-${each.key}"
  alarm_description   = each.value.description
  namespace           = each.value.namespace
  metric_name         = each.value.metric
  dimensions          = each.value.dimensions
  statistic           = "Sum"
  period              = each.value.period
  evaluation_periods  = 1
  threshold           = each.value.threshold
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching" # no visits means no data, which is fine
  alarm_actions       = [aws_sns_topic.alerts.arn]
  ok_actions          = [aws_sns_topic.alerts.arn]
}
