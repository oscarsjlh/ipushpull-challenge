# ECR Smoke-Test Example

This example creates an ECR repository for the test app in `test-app/sqs-worker` and then deploys the reusable SQS Lambda worker module with that image.

The reusable module still accepts an existing image URI. This example is intentionally outside the module boundary so production callers can keep their own build, scan, and promotion process.

## Deploy

Create the ECR repository first:

```sh
terraform -chdir=examples/ecr-test init
terraform -chdir=examples/ecr-test apply -target=aws_ecr_repository.worker
```

Build and push the test image:

```sh
eval "$(terraform -chdir=examples/ecr-test output -raw docker_login_command)"
eval "$(terraform -chdir=examples/ecr-test output -raw docker_build_command)"
eval "$(terraform -chdir=examples/ecr-test output -raw docker_push_command)"
```

Deploy the worker infrastructure:

```sh
terraform -chdir=examples/ecr-test apply
```

This smoke-test example limits queue-driven scale-out with the event source mapping's `maximum_concurrency = 2`, but it does not reserve Lambda concurrency. Reserved concurrency reduces the account's unreserved concurrency pool and can fail in small or busy AWS accounts with:

```text
InvalidParameterValueException: Specified ReservedConcurrentExecutions for function decreases account's UnreservedConcurrentExecution below its minimum value of [10].
```

## Send Test Messages

Send a successful message:

```sh
aws sqs send-message \
  --queue-url "$(terraform -chdir=examples/ecr-test output -raw queue_url)" \
  --message-body '{"type":"smoke-test","id":"ok-1"}'
```

Send a message that exercises partial batch failure handling:

```sh
aws sqs send-message \
  --queue-url "$(terraform -chdir=examples/ecr-test output -raw queue_url)" \
  --message-body '{"type":"smoke-test","id":"fail-1","fail":true}'
```

The failed message should be retried and eventually moved to the module-owned DLQ after `max_receive_count`.

## Destroy

```sh
terraform -chdir=examples/ecr-test destroy
```
