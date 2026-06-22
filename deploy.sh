#!/usr/bin/env bash
set -euo pipefail

# Inputs from action.yml env:
MANIFEST="${SF_MANIFEST:-package.xml}"
SOURCE_DIR="${SF_SOURCE_DIR:-force-app}"
TEST_LEVEL="${SF_TEST_LEVEL:-NoTestRun}"
TESTS="${SF_TESTS:-}"
DRY_RUN="${SF_DRY_RUN:-false}"
VERIFY="${SF_VERIFY:-true}"

DEPLOY_ARGS=(--target-org deploy-target --test-level "$TEST_LEVEL")
if [[ -n "$TESTS" ]]; then
  for t in $TESTS; do DEPLOY_ARGS+=(--tests "$t"); done
fi
if [[ "$DRY_RUN" == "true" ]]; then DEPLOY_ARGS+=(--dry-run); fi

if [[ -f "$MANIFEST" ]]; then
  echo "Using manifest: $MANIFEST"
  DEPLOY_ARGS+=(--manifest "$MANIFEST")
elif [[ -d "$SOURCE_DIR" ]]; then
  echo "No manifest at $MANIFEST — falling back to source-dir: $SOURCE_DIR"
  DEPLOY_ARGS+=(--source-dir "$SOURCE_DIR")
else
  echo "::error::Neither $MANIFEST nor $SOURCE_DIR exists. Cannot deploy."
  exit 1
fi

echo "::group::sf project deploy start ${DEPLOY_ARGS[*]}"
set +e
DEPLOY_OUTPUT=$(sf project deploy start "${DEPLOY_ARGS[@]}" --json 2>&1)
DEPLOY_EXIT=$?
set -e
echo "$DEPLOY_OUTPUT"
echo "::endgroup::"

# Extract deploy ID for output even on failure.
DEPLOY_ID=$(echo "$DEPLOY_OUTPUT" | jq -r '.result.id // .result.deployId // empty' 2>/dev/null || true)
STATUS=$(echo "$DEPLOY_OUTPUT" | jq -r '.result.status // empty' 2>/dev/null || true)
echo "deploy_id=$DEPLOY_ID" >> "$GITHUB_OUTPUT"
echo "status=$STATUS" >> "$GITHUB_OUTPUT"

if [[ $DEPLOY_EXIT -ne 0 ]]; then
  echo "::error::Deploy failed."
  echo "$DEPLOY_OUTPUT" | jq -r '.result.details.componentFailures[]? | "- [\(.componentType)] \(.fullName // .fileName): \(.problem)"' 2>/dev/null || true
  exit $DEPLOY_EXIT
fi

if [[ "$VERIFY" == "true" && -f "$MANIFEST" ]]; then
  echo "::group::Post-deploy verification (listMetadata)"
  node "$GITHUB_ACTION_PATH/verify.mjs" "$MANIFEST"
  echo "::endgroup::"
fi

echo "::notice::Deploy complete (id=$DEPLOY_ID)"
