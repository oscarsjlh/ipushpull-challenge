variable "aws_region" {
  description = "AWS region for the smoke-test root configuration."
  type        = string
  default     = "eu-west-2"
}

variable "name" {
  description = "Base name for the ECR repository and module-created resources."
  type        = string
  default     = "sqs-worker-smoke-test"

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9._-]{0,59}$", var.name))
    error_message = "name must be 1-60 lowercase letters, numbers, dots, underscores, or hyphens, and start with a letter or number."
  }
}

variable "image_tag" {
  description = "Mutable image tag to deploy from the smoke-test ECR repository."
  type        = string
  default     = "local"
}

variable "outbound_test_url" {
  description = "Optional URL the test Lambda fetches for each successful message to verify outbound internet access."
  type        = string
  default     = null
}

variable "force_delete_ecr_repository" {
  description = "Whether Terraform may delete the smoke-test ECR repository even when it contains images."
  type        = bool
  default     = true
}
