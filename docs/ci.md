# CI and unsigned iOS archive

## Workflow policy

Feature and documentation PRs target `develop`. Both workflows accept only the named events for a same-repository PR with head `develop` and base `main`. Each uses one standard `macos-26` runner, a 15-minute job timeout, read-only repository access, pinned actions and exact event commit verification.

- [CI](../.github/workflows/ci.yml) runs on `pull_request` opened. It checks out the PR head SHA, chooses an available iPhone simulator running iOS 17 or later, runs the three native app-hosted framework unit test targets and builds the unsigned Debug simulator app using that device. The CI command filters `WidgetDomainTests`, `WidgetConfigurationTests` and `WidgetPresentationTests` on the shared app scheme; local QA runs all 55 tests including eight UI tests.
- [Archive](../.github/workflows/archive.yml) runs on `pull_request` closed with `merged == true`. It checks out the merge commit SHA, creates an unsigned Release device archive, validates it, compresses it and uploads only the ZIP. The cap is 50 MB with one day of artifact retention.

Push, synchronization, reopening and closed unmerged PRs do not trigger jobs. There are no runner caches or CI test artifacts. Failed or missing hosted runs are investigated before an authorized retry. Standard GitHub-hosted runner compute is free for public repositories under current policy. Artifact storage has a separate allowance (currently 500 MB on GitHub Free), shared with GitHub Packages; confirm available storage and billing limits before future runs. See [GitHub-hosted runners](https://docs.github.com/en/actions/reference/runners/github-hosted-runners), [Actions billing](https://docs.github.com/en/billing/concepts/product-billing/github-actions) and [included product usage](https://docs.github.com/en/billing/reference/product-usage-included).

## Reproduce the unsigned archive

On macOS, run from the repository root with Xcode and Python 3. These settings match the archive workflow and the output stays in a temporary directory.

```sh
ARCHIVE_DIR="$(mktemp -d)"

xcodebuild archive \
  -project WidgetLayout.xcodeproj \
  -scheme WidgetLayout \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath "$ARCHIVE_DIR/WidgetLayout.xcarchive" \
  -derivedDataPath "$ARCHIVE_DIR/archive-derived-data" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" DEVELOPMENT_TEAM="" \
  DEBUG_INFORMATION_FORMAT=dwarf STRIP_INSTALLED_PRODUCT=YES

python3 .github/scripts/prepare_archive.py \
  "$ARCHIVE_DIR/WidgetLayout.xcarchive" \
  "$ARCHIVE_DIR/WidgetLayout.xcarchive.zip"

printf '%s\n' "$ARCHIVE_DIR/WidgetLayout.xcarchive.zip"
```

The [validator](../.github/scripts/prepare_archive.py) checks the app and all three embedded dynamic frameworks for identity, minimum iOS 17.0, device arm64, Mach-O type and platform, unsigned code, install names, runtime dependency graph and runpaths. It checks the exact 19 English, Vietnamese and Japanese localization keys inside the Presentation framework, including the widget and deletion label formats. Its file allowlist rejects unrelated paths, signing material and unexpected files. It checks for private path and Debug fixture markers and compresses only the expected `.xcarchive`; ZIP integrity, entries and size must pass before upload. The optional dSYM is omitted to avoid retaining private build paths. These settings demonstrate packaging without Apple signing or an IPA export or distribution.

## Verification and offline mock

The filtered framework unit tests (47/47) and unsigned Debug simulator build passed using the local CI commands. The workflows passed local lint and trigger checks. A real unsigned arm64 Release archive containing all three dynamic frameworks was built, validated and compressed, and invalid artifact cases were rejected. Neither hosted workflow has run; artifact upload and final integration into `main` remain pending.

The optional [offline Secrets Manager mock](../tools/mock-secrets/README.md) demonstrates retrieval of a runtime-generated dummy JSON value and missing-resource handling through Boto3 and Moto. Its two tests and isolation checks passed on macOS Python 3.12. It uses no AWS account or network requests during testing and is independent of the app and workflows. Windows execution and real signing or cloud retrieval remain unverified and outside the current feature scope.
