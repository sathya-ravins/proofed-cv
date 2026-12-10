"""Monthly cost receipt: last month's AWS spend for this project, as JSON.

Runs on the 3rd of each month (Cost Explorer data for the previous month has
mostly settled by then) and writes cost/last-month.json to the site bucket,
which CloudFront serves next to the page.
"""

from __future__ import annotations

import json
import os
from datetime import UTC, date, datetime, timedelta
from decimal import Decimal
from typing import TYPE_CHECKING, Any

import boto3

if TYPE_CHECKING:
    from mypy_boto3_ce.client import CostExplorerClient
    from mypy_boto3_s3.client import S3Client

RECEIPT_KEY = "cost/last-month.json"
CENT = Decimal("0.01")


def previous_month(today: date) -> tuple[date, date]:
    """Start (inclusive) and end (exclusive) of the month before `today`."""
    first_of_this_month = today.replace(day=1)
    first_of_last_month = (first_of_this_month - timedelta(days=1)).replace(day=1)
    return first_of_last_month, first_of_this_month


def build_receipt(response: dict[str, Any], start: date, project: str) -> dict[str, Any]:
    (month,) = response["ResultsByTime"]
    by_service: list[tuple[str, Decimal]] = []
    currency = "USD"
    for group in month["Groups"]:
        cost = group["Metrics"]["UnblendedCost"]
        currency = cost["Unit"]
        amount = Decimal(cost["Amount"])
        if amount.quantize(CENT) > 0:
            by_service.append((group["Keys"][0], amount))
    by_service.sort(key=lambda item: item[1], reverse=True)

    # Round once at the end: summing pre-rounded lines would drift by cents.
    total = sum((amount for _, amount in by_service), Decimal(0))
    return {
        "period": start.strftime("%Y-%m"),
        "project_tag": project,
        "currency": currency,
        "total": str(total.quantize(CENT)),
        "by_service": [
            {"service": service, "amount": str(amount.quantize(CENT))}
            for service, amount in by_service
        ],
        "estimated": bool(month.get("Estimated", False)),
    }


def fetch_costs(ce: CostExplorerClient, start: date, end: date, project: str) -> dict[str, Any]:
    response = ce.get_cost_and_usage(
        TimePeriod={"Start": start.isoformat(), "End": end.isoformat()},
        Granularity="MONTHLY",
        Metrics=["UnblendedCost"],
        Filter={"Tags": {"Key": "project", "Values": [project]}},
        GroupBy=[{"Type": "DIMENSION", "Key": "SERVICE"}],
    )
    return dict(response)


def publish(s3: S3Client, bucket: str, receipt: dict[str, Any]) -> None:
    s3.put_object(
        Bucket=bucket,
        Key=RECEIPT_KEY,
        Body=json.dumps(receipt, indent=2).encode(),
        ContentType="application/json",
        CacheControl="public, max-age=3600",
    )


def handler(_event: object, _context: object) -> dict[str, Any]:
    project = os.environ["PROJECT_TAG"]
    start, end = previous_month(datetime.now(UTC).date())
    # Cost Explorer has a single endpoint, in us-east-1.
    ce = boto3.client("ce", region_name="us-east-1")
    receipt = build_receipt(fetch_costs(ce, start, end, project), start, project)
    receipt["generated_at"] = datetime.now(UTC).isoformat(timespec="seconds")
    publish(boto3.client("s3"), os.environ["SITE_BUCKET"], receipt)
    return {"period": receipt["period"], "total": receipt["total"]}
