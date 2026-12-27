"""Visitor counter: adds one visit and returns the new total."""

import json
import os

import boto3

table = boto3.resource("dynamodb").Table(os.environ["TABLE_NAME"])


def lambda_handler(event, context):
    # ADD happens inside DynamoDB in one step. Reading the number, adding one and
    # writing it back would lose visits when two people arrive together.
    response = table.update_item(
        Key={"id": "resume"},
        UpdateExpression="ADD #v :one",
        ExpressionAttributeNames={"#v": "views"},  # "views" is a reserved word
        ExpressionAttributeValues={":one": 1},
        ReturnValues="UPDATED_NEW",
    )
    return {
        "statusCode": 200,
        "headers": {"Content-Type": "application/json", "Cache-Control": "no-store"},
        "body": json.dumps({"views": int(response["Attributes"]["views"])}),
    }
