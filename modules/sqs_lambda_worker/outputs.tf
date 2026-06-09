output "lambda_function_name" {
  description = "Name of the Lambda function."
  value       = aws_lambda_function.this.function_name
}

output "lambda_function_arn" {
  description = "ARN of the Lambda function."
  value       = aws_lambda_function.this.arn
}

output "lambda_role_name" {
  description = "Name of the Lambda execution role."
  value       = aws_iam_role.lambda.name
}

output "lambda_role_arn" {
  description = "ARN of the Lambda execution role."
  value       = aws_iam_role.lambda.arn
}

output "event_source_mapping_uuid" {
  description = "UUID of the SQS Lambda event source mapping."
  value       = aws_lambda_event_source_mapping.sqs.uuid
}

output "queue_name" {
  description = "Name of the source SQS queue."
  value       = local.queue_name
}

output "queue_arn" {
  description = "ARN of the source SQS queue."
  value       = local.queue_arn
}

output "queue_url" {
  description = "URL of the source SQS queue."
  value       = local.queue_url
}

output "dlq_name" {
  description = "Name of the module-owned DLQ. Null when using an existing queue."
  value       = local.dlq_name
}

output "dlq_arn" {
  description = "ARN of the module-owned DLQ. Null when using an existing queue."
  value       = local.dlq_arn
}

output "dlq_url" {
  description = "URL of the module-owned DLQ. Null when using an existing queue."
  value       = local.dlq_url
}

output "log_group_name" {
  description = "Name of the Lambda CloudWatch log group."
  value       = aws_cloudwatch_log_group.lambda.name
}

output "alarm_arns" {
  description = "CloudWatch alarm ARNs keyed by alarm purpose. Values are null when a given alarm is disabled or not applicable."
  value = {
    lambda_errors        = try(aws_cloudwatch_metric_alarm.lambda_errors[0].arn, null)
    lambda_throttles     = try(aws_cloudwatch_metric_alarm.lambda_throttles[0].arn, null)
    queue_age            = try(aws_cloudwatch_metric_alarm.queue_age[0].arn, null)
    dlq_visible_messages = try(aws_cloudwatch_metric_alarm.dlq_visible_messages[0].arn, null)
  }
}
