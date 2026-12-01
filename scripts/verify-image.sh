#!/usr/bin/env bash
set -euo pipefail

IMAGE="${1:-ghcr.io/sheakimran/devsecops-supply-chain}"
DIGEST="${2:-}"

if [ -z "$DIGEST" ]; then
  echo "usage: $0 <image> <sha256:digest>" >&2
  exit 2
fi

cosign verify "${IMAGE}@${DIGEST}" \
  --certificate-identity-regexp 'https://github.com/sheakimran/.*' \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com

cosign verify-attestation \
  --type slsaprovenance \
  "${IMAGE}@${DIGEST}" \
  --certificate-identity-regexp 'https://github.com/sheakimran/.*' \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com

cosign verify-attestation \
  --type spdxjson \
  "${IMAGE}@${DIGEST}" \
  --certificate-identity-regexp 'https://github.com/sheakimran/.*' \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com
