"""Runs the counter against a fake DynamoDB (moto). Nothing here touches AWS."""

import importlib
import json

import boto3
import pytest
from botocore.exceptions import ClientError
from moto import mock_aws

TABLE_NAME = "resume-visitors"


@pytest.fixture
def counter(monkeypatch):
    for name in ("AWS_ACCESS_KEY_ID", "AWS_SECRET_ACCESS_KEY", "AWS_SESSION_TOKEN"):
        monkeypatch.setenv(name, "testing")
    monkeypatch.setenv("AWS_DEFAULT_REGION", "eu-central-1")
    monkeypatch.setenv("TABLE_NAME", TABLE_NAME)
    with mock_aws():
        import lambda_function

        yield importlib.reload(lambda_function)


@pytest.fixture
def table(counter):
    table = boto3.resource("dynamodb").create_table(
        TableName=TABLE_NAME,
        KeySchema=[{"AttributeName": "id", "KeyType": "HASH"}],
        AttributeDefinitions=[{"AttributeName": "id", "AttributeType": "S"}],
        BillingMode="PAY_PER_REQUEST",
    )
    table.put_item(Item={"id": "resume", "views": 1441})
    return table


def visit(counter):
    response = counter.lambda_handler({}, None)
    assert response["statusCode"] == 200
    return json.loads(response["body"])["views"]


def test_each_visit_adds_one(counter, table):
    assert visit(counter) == 1442
    assert visit(counter) == 1443


def test_total_is_saved_in_the_table(counter, table):
    visit(counter)
    assert table.get_item(Key={"id": "resume"})["Item"]["views"] == 1442


def test_total_is_a_whole_number(counter, table):
    assert type(visit(counter)) is int


def test_response_is_json_and_never_cached(counter, table):
    headers = counter.lambda_handler({}, None)["headers"]
    assert headers["Content-Type"] == "application/json"
    assert headers["Cache-Control"] == "no-store"


def test_missing_item_starts_at_one(counter, table):
    table.delete_item(Key={"id": "resume"})
    assert visit(counter) == 1


def test_missing_table_is_an_error(counter):
    # It must fail loudly: the error alarm watches for this.
    with pytest.raises(ClientError):
        counter.lambda_handler({}, None)
