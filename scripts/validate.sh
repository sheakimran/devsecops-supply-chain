#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

echo "==> node tests"
npm --prefix app test

echo "==> npm audit"
npm --prefix app audit --omit=dev --audit-level=high

echo "==> hadolint"
if command -v hadolint >/dev/null 2>&1; then
  hadolint app/Dockerfile
fi

echo "==> conftest"
if command -v conftest >/dev/null 2>&1; then
  conftest test kubernetes/deployment.yaml --policy policy/conftest
  if conftest test policy/conftest/fixtures/insecure-deployment.yaml --policy policy/conftest >/dev/null 2>&1; then
    echo "ERROR: conftest accepted an insecure deployment" >&2
    exit 1
  fi
  echo "conftest rejected the insecure fixture as expected"
else
  echo "conftest not found; skipping"
fi

echo "==> kyverno"
if command -v kyverno >/dev/null 2>&1; then
  kyverno apply policy/kyverno/validate --resource kubernetes/deployment.yaml
  if kyverno apply policy/kyverno/validate --resource policy/kyverno/fixtures/insecure-pod.yaml >/dev/null 2>&1; then
    echo "ERROR: kyverno accepted an insecure pod" >&2
    exit 1
  fi
  echo "kyverno rejected the insecure fixture as expected"
else
  echo "kyverno not found; skipping"
fi

echo "==> kubeconform"
if command -v kubeconform >/dev/null 2>&1; then
  kubeconform -strict -ignore-missing-schemas -summary kubernetes/deployment.yaml
fi

echo "==> actionlint"
if command -v actionlint >/dev/null 2>&1; then
  actionlint
fi

echo "==> shellcheck"
if command -v shellcheck >/dev/null 2>&1; then
  shellcheck scripts/*.sh
fi

echo "validation complete"
