"""Visitor counter behind CloudFront at /api/visits.

The function URL only accepts requests signed by CloudFront (Origin Access
Control), so the handler does not need its own auth or CORS handling: the
browser calls the site's own origin.
"""

from __future__ import annotations

import json
import os
from functools import cache
from typing import TYPE_CHECKING, Any

import boto3

if TYPE_CHECKING:
    from mypy_boto3_dynamodb.service_resource import Table

COUNTER_KEY = {"pk": "site"}
VISITS_PATH = "/api/visits"


@cache
def visits_table() -> Table:
    return boto3.resource("dynamodb").Table(os.environ["TABLE_NAME"])


def _response(status: int, body: dict[str, Any]) -> dict[str, Any]:
    return {
        "statusCode": status,
        "headers": {"content-type": "application/json", "cache-control": "no-store"},
        "body": json.dumps(body),
    }


def record_visit() -> int:
    # ADD on a missing attribute starts from zero, and DynamoDB applies the
    # update atomically, so two simultaneous visits both count.
    result = visits_table().update_item(
        Key=COUNTER_KEY,
        UpdateExpression="ADD visits :one",
        ExpressionAttributeValues={":one": 1},
        ReturnValues="UPDATED_NEW",
    )
    return int(result["Attributes"]["visits"])  # type: ignore[arg-type]


def current_visits() -> int:
    item = visits_table().get_item(Key=COUNTER_KEY).get("Item")
    return int(item["visits"]) if item else 0  # type: ignore[arg-type]


def handler(event: dict[str, Any], _context: object) -> dict[str, Any]:
    """Function URL entry point (payload format 2.0)."""
    if event.get("rawPath") != VISITS_PATH:
        return _response(404, {"error": "not found"})

    method = event["requestContext"]["http"]["method"]
    if method == "POST":
        return _response(200, {"visits": record_visit()})
    if method == "GET":
        return _response(200, {"visits": current_visits()})
    return _response(405, {"error": "method not allowed"})
