#!/bin/sh
set -e

EMACS_VERSION="${1:-30.2-ci}"
IMAGE="silex/emacs:${EMACS_VERSION}"
REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"

echo "Running CI checks with ${IMAGE}"
echo "Source: ${REPO_ROOT}"
echo ""

docker run --rm -v "${REPO_ROOT}:/workspace:ro" "${IMAGE}" sh -c '
  cp -r /workspace /tmp/repo && cd /tmp/repo &&
  echo "=== compile ===" && make compile &&
  echo "=== lint ===" && make lint &&
  echo "=== test ===" && make test
'
echo ""
echo "All checks passed (${IMAGE})"
