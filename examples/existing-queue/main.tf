provider "aws" {
  region = var.aws_region
}

module "worker" {
  source = "../../modules/sqs_lambda_worker"

  name           = "event-notification-worker"
  image_uri      = var.image_uri
  existing_queue = var.existing_queue

  environment_variables = {
    LOG_LEVEL = "info"
  }

  tags = {
    Application = "event-notifications"
    ManagedBy   = "terraform"
  }
}
