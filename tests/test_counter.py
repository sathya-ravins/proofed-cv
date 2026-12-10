from __future__ import annotations

import json
from collections.abc import Iterator
from typing import Any

import boto3
import pytest
from counter import handler as counter
from moto import mock_aws

TABLE = "proofed-cv-test-visits"


@pytest.fixture(autouse=True)
def visits_table(monkeypatch: pytest.MonkeyPatch) -> Iterator[None]:
    monkeypatch.setenv("TABLE_NAME", TABLE)
    monkeypatch.setenv("AWS_DEFAULT_REGION", "eu-west-2")
    # moto intercepts calls, but boto3 still needs credentials to sign them.
    monkeypatch.setenv("AWS_ACCESS_KEY_ID", "testing")
    monkeypatch.setenv("AWS_SECRET_ACCESS_KEY", "testing")
    with mock_aws():
        boto3.client("dynamodb").create_table(
            TableName=TABLE,
            KeySchema=[{"AttributeName": "pk", "KeyType": "HASH"}],
            AttributeDefinitions=[{"AttributeName": "pk", "AttributeType": "S"}],
            BillingMode="PAY_PER_REQUEST",
        )
        counter.visits_table.cache_clear()
        yield
    counter.visits_table.cache_clear()


def call(method: str, path: str = "/api/visits") -> tuple[int, dict[str, Any]]:
    event = {"rawPath": path, "requestContext": {"http": {"method": method}}}
    response = counter.handler(event, None)
    assert response["headers"]["cache-control"] == "no-store"
    return response["statusCode"], json.loads(response["body"])


def test_get_before_any_visit_is_zero() -> None:
    assert call("GET") == (200, {"visits": 0})


def test_post_increments_and_get_reads_back() -> None:
    assert call("POST") == (200, {"visits": 1})
    assert call("POST") == (200, {"visits": 2})
    assert call("GET") == (200, {"visits": 2})


def test_a_visit_is_one_atomic_update(monkeypatch: pytest.MonkeyPatch) -> None:
    # moto does not serialise concurrent writes, so a threaded test here would
    # check moto, not DynamoDB. What keeps the count right under concurrency is
    # that a visit is a single server-side ADD, never a read followed by a write.
    table = counter.visits_table()
    calls: list[str] = []
    for name in ("get_item", "put_item", "update_item"):
        original = getattr(table, name)

        def spy(*args: Any, _name: str = name, _original: Any = original, **kwargs: Any) -> Any:
            calls.append(_name)
            if _name == "update_item":
                assert kwargs["UpdateExpression"].startswith("ADD ")
            return _original(*args, **kwargs)

        monkeypatch.setattr(table, name, spy)

    call("POST")
    assert calls == ["update_item"]


def test_unknown_path_is_404() -> None:
    assert call("GET", "/api/other")[0] == 404


@pytest.mark.parametrize("method", ["PUT", "DELETE", "PATCH"])
def test_other_methods_are_rejected(method: str) -> None:
    assert call(method)[0] == 405
