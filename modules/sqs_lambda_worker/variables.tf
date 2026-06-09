variable "name" {
  description = "Base name used for the Lambda function, SQS queue, DLQ, log group, and alarms."
  type        = string

  validation {
    condition     = length(var.name) > 0 && length(var.name) <= 52
    error_message = "name must be between 1 and 52 characters so the derived IAM role name with '-lambda-role' fits AWS limits."
  }

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.name))
    error_message = "name may only contain letters, numbers, hyphens, and underscores."
  }
}

variable "image_uri" {
  description = "ECR image URI for the existing Lambda container image. Prefer immutable image digests over mutable tags."
  type        = string
}

variable "tags" {
  description = "Common tags applied to taggable resources."
  type        = map(string)
  default     = {}
}

variable "existing_queue" {
  description = "Optional externally owned standard SQS queue identity. When set, the module will not create or mutate the queue or its DLQ."
  type = object({
    arn  = string
    name = string
    url  = string
  })
  default = null

  validation {
    condition = (
      var.existing_queue == null ||
      can(regex("^arn:[^:]+:sqs:[^:]+:[0-9]{12}:[A-Za-z0-9_-]+$", var.existing_queue.arn))
    )
    error_message = "existing_queue.arn must be a standard SQS queue ARN. FIFO queues are not supported."
  }

  validation {
    condition = (
      var.existing_queue == null ||
      can(regex("^[A-Za-z0-9_-]+$", var.existing_queue.name))
    )
    error_message = "existing_queue.name must be a standard SQS queue name. FIFO queues are not supported."
  }

  validation {
    condition = (
      var.existing_queue == null ||
      can(regex("^https://", var.existing_queue.url))
    )
    error_message = "existing_queue.url must be the queue URL for the provided standard SQS queue."
  }
}

variable "lambda_timeout_seconds" {
  description = "Lambda function timeout in seconds."
  type        = number
  default     = 30

  validation {
    condition     = var.lambda_timeout_seconds >= 1 && var.lambda_timeout_seconds <= 900
    error_message = "lambda_timeout_seconds must be between 1 and 900."
  }
}

variable "memory_size" {
  description = "Lambda memory size in MB."
  type        = number
  default     = 256

  validation {
    condition     = var.memory_size >= 128 && var.memory_size <= 10240
    error_message = "memory_size must be between 128 and 10240 MB."
  }
}

variable "architectures" {
  description = "Instruction set architectures for the Lambda function."
  type        = list(string)
  default     = ["x86_64"]

  validation {
    condition     = length(var.architectures) == 1 && contains(["x86_64", "arm64"], var.architectures[0])
    error_message = "architectures must contain exactly one value: x86_64 or arm64."
  }
}

variable "environment_variables" {
  description = "Non-secret Lambda environment variables. Do not put secret values here because they are stored in Terraform state."
  type        = map(string)
  default     = {}
}

variable "image_command" {
  description = "Optional Lambda image command override."
  type        = list(string)
  default     = null
}

variable "image_entry_point" {
  description = "Optional Lambda image entry point override."
  type        = list(string)
  default     = null
}

variable "image_working_directory" {
  description = "Optional Lambda image working directory override."
  type        = string
  default     = null
}

variable "tracing_mode" {
  description = "Lambda X-Ray tracing mode."
  type        = string
  default     = "PassThrough"

  validation {
    condition     = contains(["PassThrough", "Active"], var.tracing_mode)
    error_message = "tracing_mode must be PassThrough or Active."
  }
}

variable "lambda_kms_key_arn" {
  description = "Optional customer-managed KMS key ARN for Lambda environment variable encryption."
  type        = string
  default     = null
}

variable "log_retention_in_days" {
  description = "CloudWatch log retention in days."
  type        = number
  default     = 30
}

variable "log_kms_key_id" {
  description = "Optional customer-managed KMS key ID or ARN for the CloudWatch log group."
  type        = string
  default     = null
}

variable "queue_visibility_timeout_seconds" {
  description = "Optional SQS visibility timeout override. Defaults to lambda_timeout_seconds * 6 for module-owned queues."
  type        = number
  default     = null
}

variable "queue_message_retention_seconds" {
  description = "Message retention period for the module-owned main queue and DLQ."
  type        = number
  default     = 345600

  validation {
    condition     = var.queue_message_retention_seconds >= 60 && var.queue_message_retention_seconds <= 1209600
    error_message = "queue_message_retention_seconds must be between 60 and 1209600."
  }
}

variable "queue_kms_key_arn" {
  description = "Optional customer-managed KMS key ARN for module-owned SQS queues. Defaults to SQS-managed SSE when unset."
  type        = string
  default     = null

  validation {
    condition     = var.queue_kms_key_arn == null || can(regex("^arn:[^:]+:kms:[^:]+:[0-9]{12}:key/.+", var.queue_kms_key_arn))
    error_message = "queue_kms_key_arn must be a KMS key ARN so Lambda runtime permissions can be scoped to the key."
  }
}

variable "max_receive_count" {
  description = "Number of receives before a module-owned queue moves a message to its DLQ."
  type        = number
  default     = 5

  validation {
    condition     = var.max_receive_count >= 1 && var.max_receive_count <= 1000
    error_message = "max_receive_count must be between 1 and 1000."
  }
}

variable "batch_size" {
  description = "Maximum number of records sent to the Lambda in each batch."
  type        = number
  default     = 10

  validation {
    condition     = var.batch_size >= 1 && var.batch_size <= 10000
    error_message = "batch_size must be between 1 and 10000."
  }
}

variable "maximum_batching_window_in_seconds" {
  description = "Maximum time Lambda gathers records before invoking the function."
  type        = number
  default     = 0

  validation {
    condition     = var.maximum_batching_window_in_seconds >= 0 && var.maximum_batching_window_in_seconds <= 300
    error_message = "maximum_batching_window_in_seconds must be between 0 and 300."
  }
}

variable "event_source_mapping_enabled" {
  description = "Whether the SQS event source mapping is enabled."
  type        = bool
  default     = true
}

variable "enable_partial_batch_responses" {
  description = "Whether the SQS event source mapping enables ReportBatchItemFailures. The Lambda handler must return batchItemFailures when this is true."
  type        = bool
  default     = true
}

variable "reserved_concurrent_executions" {
  description = "Optional reserved concurrency for the Lambda function. Leave null for unreserved concurrency."
  type        = number
  default     = null

  validation {
    condition     = var.reserved_concurrent_executions == null || var.reserved_concurrent_executions > 0
    error_message = "reserved_concurrent_executions must be greater than 0 when set."
  }
}

variable "maximum_concurrency" {
  description = "Optional maximum concurrency for the SQS event source mapping."
  type        = number
  default     = null

  validation {
    condition     = var.maximum_concurrency == null || (var.maximum_concurrency >= 2 && var.maximum_concurrency <= 1000)
    error_message = "maximum_concurrency must be between 2 and 1000 when set."
  }
}

variable "vpc_subnet_ids" {
  description = "Optional subnet IDs for VPC-enabled Lambda networking. Must be supplied together with vpc_security_group_ids."
  type        = list(string)
  default     = []
}

variable "vpc_security_group_ids" {
  description = "Optional security group IDs for VPC-enabled Lambda networking. Must be supplied together with vpc_subnet_ids."
  type        = list(string)
  default     = []
}

variable "additional_policy_json" {
  description = "Optional additional inline IAM policy JSON for application-specific runtime permissions."
  type        = string
  default     = null
}

variable "additional_policy_arns" {
  description = "Optional managed policy ARNs to attach to the Lambda execution role for application-specific runtime permissions."
  type        = list(string)
  default     = []
}

variable "enable_alarms" {
  description = "Whether to create default CloudWatch alarms."
  type        = bool
  default     = true
}

variable "alarm_actions" {
  description = "Actions to execute when alarms enter ALARM state."
  type        = list(string)
  default     = []
}

variable "ok_actions" {
  description = "Actions to execute when alarms enter OK state."
  type        = list(string)
  default     = []
}

variable "insufficient_data_actions" {
  description = "Actions to execute when alarms have insufficient data."
  type        = list(string)
  default     = []
}

variable "lambda_error_threshold" {
  description = "Error count threshold for the Lambda errors alarm."
  type        = number
  default     = 1
}

variable "lambda_throttle_threshold" {
  description = "Throttle count threshold for the Lambda throttles alarm."
  type        = number
  default     = 1
}

variable "queue_age_threshold_seconds" {
  description = "Approximate age of oldest visible queue message, in seconds, before alarming."
  type        = number
  default     = 300
}

variable "dlq_visible_messages_threshold" {
  description = "Visible message count threshold for the DLQ alarm."
  type        = number
  default     = 1
}
