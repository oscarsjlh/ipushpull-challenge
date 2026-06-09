provider "aws" {
  region  = var.aws_region
  profile = "oscar-lab"
}

locals {
  image_uri = "${aws_ecr_repository.worker.repository_url}:${var.image_tag}"

  lambda_environment_variables = merge(
    {
      LOG_LEVEL = "info"
    },
    var.outbound_test_url == null ? {} : {
      OUTBOUND_TEST_URL = var.outbound_test_url
    }
  )
}

resource "aws_ecr_repository" "worker" {
  name                 = var.name
  image_tag_mutability = "MUTABLE"
  force_delete         = var.force_delete_ecr_repository

  image_scanning_configuration {
    scan_on_push = true
  }

  encryption_configuration {
    encryption_type = "AES256"
  }

  tags = {
    Application = "event-notifications"
    ManagedBy   = "terraform"
    Purpose     = "module-smoke-test"
  }
}

resource "aws_ecr_lifecycle_policy" "worker" {
  repository = aws_ecr_repository.worker.name

  policy = jsonencode({
    rules = [
      {
        rulePriority = 1
        description  = "Keep the last 10 smoke-test images."
        selection = {
          tagStatus   = "any"
          countType   = "imageCountMoreThan"
          countNumber = 10
        }
        action = {
          type = "expire"
        }
      }
    ]
  })
}

module "worker" {
  source = "../../modules/sqs_lambda_worker"

  name      = var.name
  image_uri = local.image_uri

  lambda_timeout_seconds = 10
  memory_size            = 128
  maximum_concurrency    = 2
  environment_variables  = local.lambda_environment_variables

  tags = {
    Application = "event-notifications"
    ManagedBy   = "terraform"
    Purpose     = "module-smoke-test"
  }
}
