from __future__ import annotations

import json
from collections.abc import Iterator
from datetime import date
from typing import Any

import boto3
import pytest
from botocore.stub import Stubber
from cost_receipt import handler as receipt
from moto import mock_aws

BUCKET = "proofed-cv-test-site"


def ce_response(groups: list[tuple[str, str]], estimated: bool = False) -> dict[str, Any]:
    return {
        "ResultsByTime": [
            {
                "TimePeriod": {"Start": "2026-11-01", "End": "2026-12-01"},
                "Total": {},
                "Groups": [
                    {
                        "Keys": [service],
                        "Metrics": {"UnblendedCost": {"Amount": amount, "Unit": "USD"}},
                    }
                    for service, amount in groups
                ],
                "Estimated": estimated,
            }
        ],
        "DimensionValueAttributes": [],
    }


@pytest.mark.parametrize(
    ("today", "expected"),
    [
        (date(2026, 12, 3), (date(2026, 11, 1), date(2026, 12, 1))),
        (date(2027, 1, 3), (date(2026, 12, 1), date(2027, 1, 1))),
        (date(2028, 3, 31), (date(2028, 2, 1), date(2028, 3, 1))),
    ],
)
def test_previous_month(today: date, expected: tuple[date, date]) -> None:
    assert receipt.previous_month(today) == expected


def test_receipt_sorts_services_and_drops_sub_cent_lines() -> None:
    response = ce_response(
        [
            ("AWS Lambda", "0.0000123"),
            ("Amazon CloudFront", "0.0412"),
            ("Amazon Simple Storage Service", "0.1034"),
            ("Amazon DynamoDB", "0.004"),
        ]
    )
    built = receipt.build_receipt(response, date(2026, 11, 1), "proofed-cv")
    assert built["period"] == "2026-11"
    assert [line["service"] for line in built["by_service"]] == [
        "Amazon Simple Storage Service",
        "Amazon CloudFront",
    ]
    assert [line["amount"] for line in built["by_service"]] == ["0.10", "0.04"]


def test_total_is_rounded_once_not_summed_from_rounded_lines() -> None:
    # Each line rounds to 0.01 (sum 0.03), but the true total 0.0447 rounds to 0.04.
    response = ce_response([("A", "0.0149"), ("B", "0.0149"), ("C", "0.0149")])
    assert receipt.build_receipt(response, date(2026, 11, 1), "proofed-cv")["total"] == "0.04"


def test_free_month_has_zero_total_and_no_lines() -> None:
    built = receipt.build_receipt(ce_response([], estimated=True), date(2026, 11, 1), "proofed-cv")
    assert (built["total"], built["by_service"], built["estimated"]) == ("0.00", [], True)


def test_fetch_costs_filters_by_project_tag_and_groups_by_service() -> None:
    ce = boto3.client(
        "ce",
        region_name="us-east-1",
        aws_access_key_id="testing",
        aws_secret_access_key="testing",
    )
    expected_params = {
        "TimePeriod": {"Start": "2026-11-01", "End": "2026-12-01"},
        "Granularity": "MONTHLY",
        "Metrics": ["UnblendedCost"],
        "Filter": {"Tags": {"Key": "project", "Values": ["proofed-cv"]}},
        "GroupBy": [{"Type": "DIMENSION", "Key": "SERVICE"}],
    }
    # Stubber checks the request against the real Cost Explorer API model.
    with Stubber(ce) as stub:
        stub.add_response("get_cost_and_usage", ce_response([("A", "1")]), expected_params)
        receipt.fetch_costs(ce, date(2026, 11, 1), date(2026, 12, 1), "proofed-cv")
        stub.assert_no_pending_responses()


@pytest.fixture
def site_bucket(monkeypatch: pytest.MonkeyPatch) -> Iterator[None]:
    monkeypatch.setenv("AWS_DEFAULT_REGION", "eu-west-2")
    monkeypatch.setenv("AWS_ACCESS_KEY_ID", "testing")
    monkeypatch.setenv("AWS_SECRET_ACCESS_KEY", "testing")
    monkeypatch.setenv("SITE_BUCKET", BUCKET)
    monkeypatch.setenv("PROJECT_TAG", "proofed-cv")
    with mock_aws():
        boto3.client("s3").create_bucket(
            Bucket=BUCKET, CreateBucketConfiguration={"LocationConstraint": "eu-west-2"}
        )
        yield


def test_handler_writes_receipt_to_the_site_bucket(
    site_bucket: None, monkeypatch: pytest.MonkeyPatch
) -> None:
    ce = boto3.client("ce", region_name="us-east-1")
    stub = Stubber(ce)
    stub.add_response("get_cost_and_usage", ce_response([("Amazon CloudFront", "0.0412")]))
    stub.activate()
    real_client = boto3.client
    monkeypatch.setattr(
        boto3,
        "client",
        lambda service, **kwargs: ce if service == "ce" else real_client(service, **kwargs),
    )

    summary = receipt.handler({}, None)

    stored = boto3.client("s3").get_object(Bucket=BUCKET, Key="cost/last-month.json")
    body = json.loads(stored["Body"].read())
    assert summary == {"period": body["period"], "total": "0.04"}
    assert body["by_service"] == [{"service": "Amazon CloudFront", "amount": "0.04"}]
    assert stored["ContentType"] == "application/json"
    assert stored["CacheControl"] == "public, max-age=3600"
    assert "generated_at" in body
