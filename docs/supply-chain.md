# Supply-chain design

## Threat model

| Threat | Example | Control in this repo | Residual risk |
|---|---|---|---|
| Source tampering | A malicious commit changes the app | Branch protection, review, CI on PR | Requires repository settings outside the code |
| Dependency compromise | A transitive package is malicious | Lockfile, `npm ci`, audit, Dependabot, SBOM | Audit does not catch a brand-new malicious package |
| Build tampering | A runner modifies the image | OIDC-bound signature, SLSA provenance, digest deploy | GitHub account/runner compromise remains |
| Registry tag mutation | `1.0.0` is overwritten | Deploy by digest; Kyverno `mutateDigest` | Registry account compromise |
| Unsigned image | An attacker pushes an image | Kyverno verifies keyless signature and identity | Policy must be installed and enforced |
| Vulnerable base image | A CVE in Node or Debian | Trivy image scan, Dependabot, rebuild | Zero-days and unused code paths |
| Over-privileged container | Container escape | Non-root, read-only root, drop ALL, seccomp, NetworkPolicy | Kernel/runtime vulnerabilities |

## Control matrix

| Layer | Control | Where |
|---|---|---|
| Source | PR review, CODEOWNERS, signed commits (recommended) | Repository settings |
| Dependencies | Exact versions, lockfile, `npm ci`, audit | `app/package.json`, `app/package-lock.json` |
| Tests | Node test runner, HTTP behavior, metrics | `app/test/` |
| Dockerfile | Multi-stage, distroless, non-root, health check | `app/Dockerfile` |
| Kubernetes | Restricted Pod Security, probes, resources, PDB, NetworkPolicy | `kubernetes/deployment.yaml` |
| Policy | Conftest deny rules and Kyverno ClusterPolicies | `policy/` |
| Image scan | Trivy CRITICAL/HIGH on the pushed digest | `.github/workflows/release.yml` |
| SBOM | Syft SPDX JSON, uploaded and attested | Release workflow |
| Signature | Cosign keyless, GitHub OIDC, Rekor | Release workflow |
| Provenance | SLSA container generator | Release workflow |
| Admission | Kyverno `verifyImages` | `policy/kyverno/verify/` |

## SLSA

SLSA Build levels describe how trustworthy the provenance is:

- **L1:** provenance exists but can be forged.
- **L2:** hosted build platform, signed provenance.
- **L3:** hardened build platform, non-forgeable provenance, isolated build steps.

This repository uses `slsa-framework/slsa-github-generator` for container provenance. The generator produces a non-forgeable statement for the pushed digest and records the source repository, commit, workflow and builder. It does **not** make the build hermetic, reproducible or free of compromised dependencies. Treat it as evidence, not a guarantee.

## Keyless signing

1. The release job requests an OIDC token from GitHub Actions (`id-token: write`).
2. Cosign exchanges it with Fulcio for a short-lived certificate bound to the workflow identity.
3. Cosign signs the image digest and uploads the signature to the registry; the signing event is recorded in Rekor.
4. Verification checks the signature, the certificate identity, the OIDC issuer and the transparency log.

Verification is only meaningful with a pinned identity:

```bash
cosign verify "${IMAGE}@${DIGEST}" \
  --certificate-identity-regexp 'https://github.com/sheakimran/devsecops-supply-chain/.github/workflows/release.yml@refs/tags/v.*' \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com
```

`--certificate-identity-regexp '.*'` would accept any signer and defeats the purpose.

## SBOM

Syft generates SPDX JSON from the image digest. The SBOM is uploaded as a workflow artifact and attested with `actions/attest-sbom`, binding it to the image digest. Consumers can list packages and check whether a CVE affects a deployed digest without rebuilding.

## Policy gates

**Conftest** runs before deployment and checks a Deployment object for:

- non-root pod, RuntimeDefault seccomp, no host namespaces
- no privilege escalation, read-only root, all capabilities dropped
- CPU/memory requests and limits
- liveness and readiness probes
- explicit image tag/digest, no `latest`
- at least two replicas and no service-account token automount

**Kyverno** enforces the same class of rules at admission, plus keyless signature verification. The `validate/` policies are safe to apply before signing exists; the `verify/` policy must be applied after the first signed release.

Negative fixtures are committed so CI proves the policies reject bad input. A policy that only sees compliant manifests is untested.

## Exceptions

An exception must be narrow and temporary:

1. Name the finding and the affected digest or package.
2. State the compensating control.
3. Set an expiry date and an owner.
4. Record it in the PR and in the vulnerability tracker.

For Trivy, use a reviewed `.trivyignore` entry with an expiry comment, not `exit-code: 0` globally. For Kyverno, use a `PolicyException` with a named resource, not a policy-wide disable.

## Verification

```bash
# Signature
cosign verify "${IMAGE}@${DIGEST}" \
  --certificate-identity-regexp 'https://github.com/sheakimran/.*' \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com

# Provenance
cosign verify-attestation --type slsaprovenance \
  "${IMAGE}@${DIGEST}" \
  --certificate-identity-regexp 'https://github.com/sheakimran/.*' \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com

# SBOM attestation
cosign verify-attestation --type spdxjson \
  "${IMAGE}@${DIGEST}" \
  --certificate-identity-regexp 'https://github.com/sheakimran/.*' \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com

# All associated artifacts
cosign tree "${IMAGE}@${DIGEST}"

# GitHub-native attestation
gh attestation verify "oci://${IMAGE}@${DIGEST}" --repo sheakimran/devsecops-supply-chain
```

## Limits

- A signature proves who signed; it does not prove the code is safe.
- An SBOM lists components; it does not prove they are vulnerability-free.
- SLSA provenance raises the cost of tampering; it does not eliminate a compromised maintainer or runner.
- Admission control only works if the policy is installed and the webhook is healthy; monitor Kyverno itself.
