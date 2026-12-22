import json
import logging
import os
import tempfile
import unittest
import uuid
from contextlib import contextmanager
from pathlib import Path
from unittest.mock import patch


REGION = "us-east-1"


@contextmanager
def mocked_secrets_client():
    with tempfile.TemporaryDirectory() as directory, patch.dict(os.environ):
        # Clear inherited profiles, credentials, endpoints, proxy and Moto settings.
        for key in tuple(os.environ):
            name = key.upper()
            if name.startswith(("AWS_", "BOTO_", "MOTO_")) or name in {
                "HTTP_PROXY", "HTTPS_PROXY", "ALL_PROXY", "NO_PROXY"
            }:
                del os.environ[key]

        folder = Path(directory)
        os.environ.update({
            "AWS_ACCESS_KEY_ID": "mock-access",
            "AWS_SECRET_ACCESS_KEY": "mock-secret",
            "AWS_SESSION_TOKEN": "mock-token",
            "AWS_DEFAULT_REGION": REGION,
            "AWS_EC2_METADATA_DISABLED": "true",
            "AWS_SHARED_CREDENTIALS_FILE": str(folder / "credentials"),
            "AWS_CONFIG_FILE": str(folder / "config"),
            "BOTO_CONFIG": str(folder / "boto.cfg"),
        })

        previous_logging_level = logging.root.manager.disable
        logging.disable(logging.CRITICAL)
        try:
            from botocore.httpsession import URLLib3Session

            # Moto intercepts the SDK request before this real HTTP transport.
            with patch.object(URLLib3Session, "send", side_effect=AssertionError("HTTP is disabled")) as transport:
                import boto3
                from moto import mock_aws

                with mock_aws(config={"core": {
                    "mock_credentials": True,
                    "reset_boto3_session": True,
                    "service_whitelist": ["secretsmanager"],
                }}):
                    session = boto3.Session(region_name=REGION)
                    client = session.client("secretsmanager")
                    try:
                        yield client
                    finally:
                        client.close()

                if transport.called:
                    raise AssertionError("Mock attempted HTTP transport")
        finally:
            logging.disable(previous_logging_level)


class MockSigningSecretsTests(unittest.TestCase):
    def test_retrieves_generated_dummy_secret_string(self):
        name = f"mock-signing-{uuid.uuid4()}"
        payload = {
            "certificatePlaceholder": f"mock-{uuid.uuid4()}",
            "passphrasePlaceholder": f"mock-{uuid.uuid4()}",
        }
        try:
            with mocked_secrets_client() as client:
                client.create_secret(Name=name, SecretString=json.dumps(payload))
                response = client.get_secret_value(SecretId=name)
                retrieved = json.loads(response["SecretString"])
                matches = retrieved == payload
        except Exception:
            raise AssertionError("Mock create or retrieval failed") from None

        self.assertTrue(matches, "Retrieved dummy payload differed")

    def test_missing_secret_returns_resource_not_found(self):
        code = None
        try:
            with mocked_secrets_client() as client:
                try:
                    client.get_secret_value(SecretId=f"missing-{uuid.uuid4()}")
                except client.exceptions.ResourceNotFoundException as error:
                    code = error.response.get("Error", {}).get("Code")
        except Exception:
            raise AssertionError("Mock missing-secret check failed") from None

        self.assertTrue(code == "ResourceNotFoundException", "Expected a missing resource error")


if __name__ == "__main__":
    unittest.main()
