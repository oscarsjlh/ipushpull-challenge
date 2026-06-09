locals {
  ecr_registry = split("/", aws_ecr_repository.worker.repository_url)[0]
  app_dir      = abspath("${path.module}/../../test-app/sqs-worker")
}

output "ecr_repository_url" {
  description = "URL of the smoke-test ECR repository."
  value       = aws_ecr_repository.worker.repository_url
}

output "image_uri" {
  description = "Image URI consumed by the Lambda module."
  value       = local.image_uri
}

output "docker_login_command" {
  description = "Command to authenticate Docker to this ECR registry."
  value       = "aws ecr get-login-password --region ${var.aws_region} | docker login --username AWS --password-stdin ${local.ecr_registry}"
}

output "docker_build_command" {
  description = "Command to build the test app image for the module default Lambda architecture."
  value       = "docker buildx build --platform linux/amd64 -t ${local.image_uri} ${local.app_dir}"
}

output "docker_push_command" {
  description = "Command to push the test app image to ECR."
  value       = "docker push ${local.image_uri}"
}

output "queue_url" {
  description = "Source queue URL."
  value       = module.worker.queue_url
}

output "lambda_function_name" {
  description = "Lambda function name."
  value       = module.worker.lambda_function_name
}
