# Offline signing-material retrieval mock

This optional development test exercises the Boto3 Secrets Manager API against an in-memory Moto backend. It creates and retrieves a runtime-generated dummy JSON payload, then checks the missing-secret error code. No actual signing material is used. The app and GitHub Actions workflows have no dependency on this example.

The test isolates inherited AWS configuration, profiles, credentials, endpoint settings and Moto overrides. Credential and config file paths point to nonexistent files in a temporary directory. The SDK HTTP transport is blocked before a session or client is created. Test output is limited to outcomes and fixed failure messages. The original environment and mocks are restored after each test.

## Run locally

Use Python 3.12 and run the commands from `tools/mock-secrets`. An internet connection is needed for the initial dependency installation. The installed tests run offline.

### macOS

```sh
python3 -m venv .venv
.venv/bin/python -m pip install -r requirements.txt
.venv/bin/python -m unittest -v
```

### Windows (PowerShell)

```powershell
py -3.12 -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
.\.venv\Scripts\python.exe -m unittest -v
```

Verified locally on macOS with Python 3.12. Windows commands have not been executed. No AWS account, credentials, server, open port or signing configuration are required. Actual cloud retrieval, signing and device distribution would require a separate implementation and authorization.

References: [Moto Secrets Manager support](https://docs.getmoto.org/en/stable/docs/services/secretsmanager.html), [Boto3 GetSecretValue](https://docs.aws.amazon.com/boto3/latest/reference/services/secretsmanager/client/get_secret_value.html).
