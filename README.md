# SQS Lambda Worker Terraform Module

This repository contains a reusable Terraform module for a common AWS worker pattern:

- an existing Lambda container image in ECR
- a standard SQS queue
- a Lambda event source mapping that polls the queue
- a DLQ for failed messages
- least-privilege runtime IAM
- explicit CloudWatch logs
- default CloudWatch alarms

The module is intended to be production-shaped rather than exhaustive. It keeps application image delivery, provider configuration, network infrastructure, producer permissions, and secret value management outside the module boundary.

## Usage

```hcl
module "worker" {
  source = "./modules/sqs_lambda_worker"

  name      = "event-notification-worker"
  image_uri = "123456789012.dkr.ecr.eu-west-2.amazonaws.com/event-worker@sha256:..."

  environment_variables = {
    LOG_LEVEL = "info"
  }

  tags = {
    Application = "event-notifications"
    ManagedBy   = "terraform"
  }
}
```

See `examples/basic` for a small root configuration. The reusable module declares provider requirements, but does not configure the AWS provider or backend. Callers own region, credentials, assume-role behavior, and state.

For a hands-on smoke test with a disposable ECR repository and a tiny Lambda container app, see `examples/ecr-test` and `test-app/sqs-worker`. That fixture is intentionally separate from the reusable module because production callers should keep image build, scan, promotion, and ECR ownership in their own delivery pipeline.

## Defaults

The default module path creates:

- a container-image Lambda function
- a standard SQS queue
- a DLQ
- an SQS event source mapping
- an explicit CloudWatch log group
- a Lambda execution role and scoped inline policy
- Lambda error and throttle alarms
- source queue age alarm
- DLQ visible messages alarm

The Lambda runs outside a VPC by default. That gives it outbound internet access without requiring NAT gateways, route tables, or VPC endpoints.

## Existing Queue Mode

Pass `existing_queue` to consume an externally owned standard queue:

```hcl
module "worker" {
  source = "./modules/sqs_lambda_worker"

  name      = "event-notification-worker"
  image_uri = "123456789012.dkr.ecr.eu-west-2.amazonaws.com/event-worker@sha256:..."

  existing_queue = {
    arn  = "arn:aws:sqs:eu-west-2:123456789012:event-notifications"
    name = "event-notifications"
    url  = "https://sqs.eu-west-2.amazonaws.com/123456789012/event-notifications"
  }
}
```

In existing queue mode, the module does not create, look up, or mutate the queue. Visibility timeout, retention, encryption, redrive policy, and any DLQ remain the queue owner's responsibility. The module still creates the Lambda function, IAM role, log group, event source mapping, and applicable alarms. The DLQ alarm is only created when the module owns the DLQ.

## Lambda Contract

The container image must implement the AWS Lambda SQS event contract.

Partial batch responses are enabled by default with `enable_partial_batch_responses = true`. In that mode the event source mapping uses `ReportBatchItemFailures`, and the function should return failed message IDs in the `batchItemFailures` response shape. If the function does not do this, failed records can cause more duplicate work than necessary.

Set `enable_partial_batch_responses = false` only for handlers that use the simpler whole-batch failure model, where throwing an exception causes the entire batch to be retried.

The function should complete within `lambda_timeout_seconds`, throw or report failures consistently, avoid logging secrets, and perform any outbound HTTP requests itself. This module provides the infrastructure path; it does not include application handler code.

## Timeouts And Batching

`lambda_timeout_seconds` defaults to `30`. For module-owned queues, visibility timeout defaults to six times the Lambda timeout. Caller-provided queue visibility timeout values must also be at least six times the Lambda timeout.

Batch controls:

- `batch_size` defaults to `10`
- `maximum_batching_window_in_seconds` defaults to `0`
- if `batch_size` is greater than `10`, the batching window must be at least `1`

The module supports standard SQS queues only. FIFO queues are intentionally out of scope for this version because they carry different naming, producer, ordering, and throughput semantics.

## Concurrency

Two optional controls are available:

- `reserved_concurrent_executions` caps the Lambda function's reserved concurrency.
- `maximum_concurrency` caps how many concurrent Lambda invocations this SQS event source mapping can drive.

When both are set, `maximum_concurrency` should be less than or equal to `reserved_concurrent_executions`; the module validates that relationship. These controls are useful for protecting account concurrency and downstream APIs from sudden queue-driven scale-out.

## Networking

By default, the Lambda is not attached to a VPC. To attach it to a VPC, provide both `vpc_subnet_ids` and `vpc_security_group_ids`:

```hcl
module "worker" {
  source = "./modules/sqs_lambda_worker"

  name                   = "event-notification-worker"
  image_uri              = "123456789012.dkr.ecr.eu-west-2.amazonaws.com/event-worker@sha256:..."
  vpc_subnet_ids         = ["subnet-0123456789abcdef0"]
  vpc_security_group_ids = ["sg-0123456789abcdef0"]
}
```

In VPC mode, the caller must provide a valid egress path such as NAT, required VPC endpoints, or another approved route. Without that, the Lambda may lose outbound internet access. VPCs, subnets, route tables, NAT gateways, and security groups are not created by this module.

## Secrets And Configuration

`environment_variables` is intended for non-secret configuration only. Terraform stores Lambda environment variables in state, so secret values should not be passed through Terraform variables, `.tfvars`, or this map.

For secrets, pass identifiers such as Secrets Manager ARNs or SSM parameter names as non-secret config, then grant runtime read access through `additional_policy_json` or `additional_policy_arns`.

## Encryption

The module uses AWS-managed encryption defaults. Callers can supply customer-managed keys when required:

- `queue_kms_key_arn` for module-owned SQS queues
- `log_kms_key_id` for the CloudWatch log group
- `lambda_kms_key_arn` for Lambda environment encryption

When `queue_kms_key_arn` is supplied, the module applies that key to the module-owned source queue and DLQ and grants the Lambda execution role scoped `kms:Decrypt` and `kms:GenerateDataKey` access to that key. Existing queue mode is different: the existing queue owner remains responsible for encryption configuration and any matching KMS permissions.

The module does not create KMS keys. Key ownership, aliases, rotation, policies, and cross-account access are platform/security concerns.

## IAM Extension Points

The module creates a Lambda execution role with permissions scoped to:

- writing logs to the function log group
- consuming messages from the source queue
- managing VPC network interfaces only when VPC mode is enabled
- writing X-Ray traces only when `tracing_mode = "Active"`

Use `additional_policy_json` or `additional_policy_arns` for application-specific runtime permissions.

## Observability

Alarms are enabled by default and can be disabled with `enable_alarms = false`.

Default alarms cover:

- Lambda `Errors`
- Lambda `Throttles`
- source queue `ApproximateAgeOfOldestMessage`
- DLQ `ApproximateNumberOfMessagesVisible` for module-owned DLQs

`alarm_actions`, `ok_actions`, and `insufficient_data_actions` default to empty lists so teams can wire the alarms into their own notification or incident routing.

## Important Inputs

| Input | Default | Notes |
| --- | --- | --- |
| `name` | required | Base name for derived resources. Limited to 52 characters so the derived IAM role name fits AWS limits. |
| `image_uri` | required | Existing Lambda container image URI. Prefer an immutable digest. |
| `existing_queue` | `null` | Externally owned standard queue identity object with `arn`, `name`, and `url`. |
| `lambda_timeout_seconds` | `30` | Lambda timeout. |
| `queue_visibility_timeout_seconds` | `null` | Defaults to six times Lambda timeout for module-owned queues. |
| `queue_kms_key_arn` | `null` | Customer-managed KMS key ARN for module-owned SQS queues; grants scoped runtime KMS access. |
| `batch_size` | `10` | SQS event source batch size. |
| `maximum_batching_window_in_seconds` | `0` | Event source batching window. |
| `enable_partial_batch_responses` | `true` | Enables `ReportBatchItemFailures`; handler must return `batchItemFailures`. |
| `reserved_concurrent_executions` | `null` | Optional Lambda reserved concurrency. |
| `maximum_concurrency` | `null` | Optional SQS event source maximum concurrency. |
| `environment_variables` | `{}` | Non-secret runtime config only. |
| `enable_alarms` | `true` | Creates default CloudWatch alarms. |
| `vpc_subnet_ids` | `[]` | Optional VPC mode; requires security groups too. |
| `vpc_security_group_ids` | `[]` | Optional VPC mode; requires subnets too. |

## Outputs

The module exposes:

- Lambda function name and ARN
- Lambda execution role name and ARN
- event source mapping UUID
- source queue name, ARN, and URL
- DLQ name, ARN, and URL when module-owned
- log group name
- alarm ARNs

## Migration Notes

This version hardens the public interface in a few places:

- `existing_queue_arn` has been replaced by `existing_queue = { arn, name, url }` so existing queue mode no longer parses ARNs or performs provider-region-dependent queue lookups.
- `queue_kms_master_key_id` has been replaced by `queue_kms_key_arn` so the module can grant scoped Lambda runtime KMS permissions.
- `name` is now limited to 52 characters because the derived `-lambda-role` name must fit the IAM role name limit.
- `enable_partial_batch_responses` now makes the event source mapping's partial batch failure contract explicit; it defaults to `true` to preserve the previous behavior.

## Out Of Scope

The module deliberately does not handle:

- Lambda application code
- image build, test, scan, push, or ECR repository creation
- AWS credentials
- provider or backend configuration
- VPC, subnet, route table, NAT gateway, endpoint, or security group creation
- KMS key creation
- producer application infrastructure or producer IAM permissions
- FIFO queues
- deployment in this repository

## Verification

Run formatting and validation locally:

```sh
terraform fmt -recursive
terraform -chdir=examples/basic init
terraform -chdir=examples/basic validate
```

`terraform init` downloads the AWS provider and requires network access.
