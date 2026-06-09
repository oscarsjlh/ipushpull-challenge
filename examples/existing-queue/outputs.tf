output "queue_url" {
  description = "Externally owned source queue URL."
  value       = module.worker.queue_url
}

output "lambda_function_name" {
  description = "Lambda function name."
  value       = module.worker.lambda_function_name
}
