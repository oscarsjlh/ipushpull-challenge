variable "aws_region" {
  description = "AWS region for the example root configuration."
  type        = string
  default     = "eu-west-2"
}

variable "image_uri" {
  description = "Existing ECR image URI for the Lambda function."
  type        = string
}

variable "existing_queue" {
  description = "Externally owned standard SQS queue consumed by the worker."
  type = object({
    arn  = string
    name = string
    url  = string
  })
}
