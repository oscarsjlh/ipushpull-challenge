locals {
  use_existing_queue = var.existing_queue != null
  use_queue_kms_key  = !local.use_existing_queue && var.queue_kms_key_arn != null

  effective_visibility_timeout_seconds = coalesce(
    var.queue_visibility_timeout_seconds,
    var.lambda_timeout_seconds * 6
  )

  has_vpc_config = length(var.vpc_subnet_ids) > 0 && length(var.vpc_security_group_ids) > 0
  has_image_config = (
    var.image_command != null ||
    var.image_entry_point != null ||
    var.image_working_directory != null
  )

  queue_name = local.use_existing_queue ? var.existing_queue.name : aws_sqs_queue.main[0].name
  queue_arn  = local.use_existing_queue ? var.existing_queue.arn : aws_sqs_queue.main[0].arn
  queue_url  = local.use_existing_queue ? var.existing_queue.url : aws_sqs_queue.main[0].url

  dlq_name = local.use_existing_queue ? null : aws_sqs_queue.dlq[0].name
  dlq_arn  = local.use_existing_queue ? null : aws_sqs_queue.dlq[0].arn
  dlq_url  = local.use_existing_queue ? null : aws_sqs_queue.dlq[0].url
}

resource "aws_sqs_queue" "dlq" {
  count = local.use_existing_queue ? 0 : 1

  name                       = "${var.name}-dlq"
  message_retention_seconds  = var.queue_message_retention_seconds
  kms_master_key_id          = var.queue_kms_key_arn
  sqs_managed_sse_enabled    = var.queue_kms_key_arn == null ? true : null
  visibility_timeout_seconds = local.effective_visibility_timeout_seconds

  tags = var.tags
}

resource "aws_sqs_queue" "main" {
  count = local.use_existing_queue ? 0 : 1

  name                       = var.name
  message_retention_seconds  = var.queue_message_retention_seconds
  visibility_timeout_seconds = local.effective_visibility_timeout_seconds
  kms_master_key_id          = var.queue_kms_key_arn
  sqs_managed_sse_enabled    = var.queue_kms_key_arn == null ? true : null

  redrive_policy = jsonencode({
    deadLetterTargetArn = aws_sqs_queue.dlq[0].arn
    maxReceiveCount     = var.max_receive_count
  })

  tags = var.tags

  lifecycle {
    precondition {
      condition     = local.effective_visibility_timeout_seconds >= var.lambda_timeout_seconds * 6
      error_message = "queue_visibility_timeout_seconds must be at least six times lambda_timeout_seconds."
    }
  }
}

resource "aws_cloudwatch_log_group" "lambda" {
  name              = "/aws/lambda/${var.name}"
  retention_in_days = var.log_retention_in_days
  kms_key_id        = var.log_kms_key_id

  tags = var.tags
}

data "aws_iam_policy_document" "assume_role" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "lambda" {
  name               = "${var.name}-lambda-role"
  assume_role_policy = data.aws_iam_policy_document.assume_role.json

  tags = var.tags
}

data "aws_iam_policy_document" "lambda" {
  statement {
    sid = "WriteLambdaLogs"
    actions = [
      "logs:CreateLogStream",
      "logs:PutLogEvents"
    ]
    resources = ["${aws_cloudwatch_log_group.lambda.arn}:*"]
  }

  statement {
    sid = "ConsumeQueue"
    actions = [
      "sqs:ReceiveMessage",
      "sqs:DeleteMessage",
      "sqs:ChangeMessageVisibility",
      "sqs:GetQueueAttributes",
      "sqs:GetQueueUrl"
    ]
    resources = [local.queue_arn]
  }

  dynamic "statement" {
    for_each = local.use_queue_kms_key ? [1] : []

    content {
      sid = "DecryptModuleOwnedQueue"
      actions = [
        "kms:Decrypt",
        "kms:GenerateDataKey"
      ]
      resources = [var.queue_kms_key_arn]
    }
  }

  dynamic "statement" {
    for_each = local.has_vpc_config ? [1] : []

    content {
      sid = "ManageVpcNetworkInterfaces"
      actions = [
        "ec2:CreateNetworkInterface",
        "ec2:DescribeNetworkInterfaces",
        "ec2:DescribeSubnets",
        "ec2:DeleteNetworkInterface",
        "ec2:AssignPrivateIpAddresses",
        "ec2:UnassignPrivateIpAddresses"
      ]
      resources = ["*"]
    }
  }

  dynamic "statement" {
    for_each = var.tracing_mode == "Active" ? [1] : []

    content {
      sid = "WriteXRayTraces"
      actions = [
        "xray:PutTraceSegments",
        "xray:PutTelemetryRecords"
      ]
      resources = ["*"]
    }
  }
}

resource "aws_iam_role_policy" "lambda" {
  name   = "${var.name}-lambda-runtime"
  role   = aws_iam_role.lambda.id
  policy = data.aws_iam_policy_document.lambda.json
}

resource "aws_iam_role_policy" "additional" {
  count = var.additional_policy_json == null ? 0 : 1

  name   = "${var.name}-lambda-additional"
  role   = aws_iam_role.lambda.id
  policy = var.additional_policy_json
}

resource "aws_iam_role_policy_attachment" "additional" {
  for_each = toset(var.additional_policy_arns)

  role       = aws_iam_role.lambda.name
  policy_arn = each.value
}

resource "aws_lambda_function" "this" {
  function_name                  = var.name
  role                           = aws_iam_role.lambda.arn
  package_type                   = "Image"
  image_uri                      = var.image_uri
  architectures                  = var.architectures
  timeout                        = var.lambda_timeout_seconds
  memory_size                    = var.memory_size
  reserved_concurrent_executions = var.reserved_concurrent_executions
  kms_key_arn                    = var.lambda_kms_key_arn

  dynamic "environment" {
    for_each = length(var.environment_variables) > 0 ? [1] : []

    content {
      variables = var.environment_variables
    }
  }

  dynamic "image_config" {
    for_each = local.has_image_config ? [1] : []

    content {
      command           = var.image_command
      entry_point       = var.image_entry_point
      working_directory = var.image_working_directory
    }
  }

  dynamic "vpc_config" {
    for_each = local.has_vpc_config ? [1] : []

    content {
      subnet_ids         = var.vpc_subnet_ids
      security_group_ids = var.vpc_security_group_ids
    }
  }

  tracing_config {
    mode = var.tracing_mode
  }

  tags = var.tags

  depends_on = [
    aws_cloudwatch_log_group.lambda,
    aws_iam_role_policy.lambda
  ]

  lifecycle {
    precondition {
      condition = (
        length(var.vpc_subnet_ids) == 0 && length(var.vpc_security_group_ids) == 0
        ) || (
        length(var.vpc_subnet_ids) > 0 && length(var.vpc_security_group_ids) > 0
      )
      error_message = "vpc_subnet_ids and vpc_security_group_ids must both be empty or both be provided."
    }

    precondition {
      condition = (
        var.maximum_concurrency == null ||
        var.reserved_concurrent_executions == null ||
        var.maximum_concurrency <= var.reserved_concurrent_executions
      )
      error_message = "maximum_concurrency must be less than or equal to reserved_concurrent_executions when both are set."
    }
  }
}

resource "aws_lambda_event_source_mapping" "sqs" {
  event_source_arn                   = local.queue_arn
  function_name                      = aws_lambda_function.this.arn
  enabled                            = var.event_source_mapping_enabled
  batch_size                         = var.batch_size
  maximum_batching_window_in_seconds = var.maximum_batching_window_in_seconds
  function_response_types            = var.enable_partial_batch_responses ? ["ReportBatchItemFailures"] : null

  dynamic "scaling_config" {
    for_each = var.maximum_concurrency == null ? [] : [var.maximum_concurrency]

    content {
      maximum_concurrency = scaling_config.value
    }
  }

  lifecycle {
    precondition {
      condition     = var.batch_size <= 10 || var.maximum_batching_window_in_seconds >= 1
      error_message = "maximum_batching_window_in_seconds must be at least 1 when batch_size is greater than 10."
    }
  }
}
