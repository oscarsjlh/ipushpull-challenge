variable "aws_region" {
  description = "AWS region for the example root configuration."
  type        = string
  default     = "eu-west-2"
}

variable "image_uri" {
  description = "Existing ECR image URI for the Lambda function."
  type        = string
}
