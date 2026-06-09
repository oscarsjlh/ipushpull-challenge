import hashlib
import json
import os
import time
import urllib.request


LOG_LEVEL = os.environ.get("LOG_LEVEL", "info").lower()
OUTBOUND_TEST_URL = os.environ.get("OUTBOUND_TEST_URL")


def _log(level, message, **fields):
    if LOG_LEVEL != "debug" and level == "debug":
        return

    print(
        json.dumps(
            {
                "level": level,
                "message": message,
                "timestamp": int(time.time()),
                **fields,
            },
            sort_keys=True,
        )
    )


def _body_wants_failure(body):
    if body.strip().lower() == "fail":
        return True

    try:
        payload = json.loads(body)
    except json.JSONDecodeError:
        return False

    return bool(payload.get("fail"))


def _outbound_probe():
    if not OUTBOUND_TEST_URL:
        return None

    request = urllib.request.Request(
        OUTBOUND_TEST_URL,
        headers={"User-Agent": "sqs-lambda-worker-smoke-test/1.0"},
    )

    with urllib.request.urlopen(request, timeout=3) as response:
        return {"status": response.status}


def _handle_record(record):
    message_id = record["messageId"]
    body = record.get("body", "")

    if _body_wants_failure(body):
        raise ValueError("message requested failure")

    probe_result = _outbound_probe()
    _log(
        "info",
        "processed_sqs_record",
        message_id=message_id,
        body_sha256=hashlib.sha256(body.encode("utf-8")).hexdigest(),
        body_bytes=len(body.encode("utf-8")),
        approximate_receive_count=record.get("attributes", {}).get(
            "ApproximateReceiveCount"
        ),
        outbound_probe=probe_result,
    )


def handler(event, context):
    failed_items = []

    for record in event.get("Records", []):
        message_id = record.get("messageId", "unknown")

        try:
            _handle_record(record)
        except Exception as error:
            _log(
                "error",
                "failed_sqs_record",
                message_id=message_id,
                error_type=type(error).__name__,
                error=str(error),
            )
            failed_items.append({"itemIdentifier": message_id})

    return {"batchItemFailures": failed_items}
