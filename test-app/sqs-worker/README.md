# SQS Worker Test App

This is a tiny Lambda container image for manually smoke-testing the Terraform module.

The handler implements the SQS partial batch response contract used by the module:

- normal messages are logged as processed
- messages with body `fail` or JSON body `{"fail": true}` are returned in `batchItemFailures`
- `OUTBOUND_TEST_URL`, when set, is fetched once per successfully processed record to exercise Lambda outbound internet access

Build it for the module default architecture:

```sh
docker buildx build --platform linux/amd64 -t sqs-worker-smoke-test:local test-app/sqs-worker
```
