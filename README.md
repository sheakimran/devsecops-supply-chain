# DevSecOps Supply Chain

![ci](https://github.com/sheakimran/devsecops-supply-chain/actions/workflows/ci.yml/badge.svg)

A small Express API wrapped in a real, reviewable software supply-chain pipeline: dependency audit, policy-as-code, a distroless non-root image, vulnerability scanning, SPDX SBOM, keyless Cosign signature, SLSA provenance, GitHub attestation, and Kyverno admission control.

The application is deliberately simple. The engineering value is in the controls around it and in the fact that every control is expressed as code in this repository.

## What this project proves

| Competency | Evidence |
|---|---|
| Container hardening | Multi-stage build, distroless runtime, non-root UID 65532, no shell, health check without curl |
| CI security gates | `npm ci`, tests, `npm audit --audit-level=high`, Conftest, Kyverno, kubeconform, actionlint, shellcheck, hadolint, Trivy config |
| Policy as code | Rego policies for Kubernetes and Kyverno ClusterPolicies with positive and negative fixtures |
| Artifact integrity | Keyless Cosign signature bound to GitHub Actions OIDC identity |
| Provenance | SLSA container provenance generator plus GitHub SBOM attestation |
| SBOM | Syft-generated SPDX JSON, uploaded and attested |
| Admission control | Kyverno policy that verifies signatures for the image namespace |
| Least privilege | Explicit GitHub Actions permissions, no long-lived signing keys |
| Operations | Runbooks for vulnerability, signature, policy and rollback failures |

## Pipeline

```mermaid
flowchart LR
  Dev[Pull request] --> CI[CI gates]
  CI --> Test[npm test + audit]
  CI --> Policy[Conftest + Kyverno + kubeconform]
  CI --> Lint[actionlint + shellcheck + hadolint + Trivy config]
  Tag[Git tag v*] --> Build[Build and push GHCR]
  Build --> Scan[Trivy image scan]
  Scan --> SBOM[Syft SPDX SBOM]
  SBOM --> Sign[Cosign keyless sign]
  Sign --> Attest[GitHub SBOM attestation]
  Sign --> SLSA[SLSA provenance]
  Sign --> Registry[(ghcr.io)]
  Registry --> Kyverno[Kyverno verifyImages admission]
  Kyverno --> Cluster[Kubernetes]
```

## Repository layout

```text
app/                         Express 5 API, tests, distroless Dockerfile
kubernetes/deployment.yaml   Hardened Deployment, Service, PDB, NetworkPolicy
policy/conftest/             Rego deny rules + insecure fixture
policy/kyverno/validate/     Tag, resource and security-context policies
policy/kyverno/verify/       Keyless Cosign verifyImages policy
.github/workflows/ci.yml     PR gates
.github/workflows/release.yml Signed release, SBOM, attestation, provenance
scripts/validate.sh          Local equivalent of the policy and test gates
scripts/verify-image.sh      Signature, provenance and SBOM verification
docs/                        Architecture, supply-chain design, runbooks
```

## Run the app

Prerequisites: Node.js 22 or newer.

```bash
cd app
npm ci
npm test
npm start
# http://localhost:3000/healthz
# http://localhost:3000/api/items
# http://localhost:3000/metrics
```

Build the image (requires Docker):

```bash
docker build -t devsecops-supply-chain:local ./app
docker run --rm -p 3000:3000 devsecops-supply-chain:local
```

The runtime is `gcr.io/distroless/nodejs22-debian12:nonroot`. There is no shell and no package manager, so debugging uses logs and a temporary debug sidecar, not `docker exec sh`.

## Release and verification

Push a semver tag:

```bash
git tag v1.0.0
git push origin v1.0.0
```

The release workflow builds `ghcr.io/<owner>/<repo>`, scans the pushed digest, generates `sbom.spdx.json`, signs keylessly, attests the SBOM, and calls the SLSA container generator.

Verify a digest:

```bash
IMAGE=ghcr.io/sheakimran/devsecops-supply-chain
DIGEST=sha256:<digest-from-the-release-log>

cosign verify "${IMAGE}@${DIGEST}" \
  --certificate-identity-regexp 'https://github.com/sheakimran/.*' \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com

cosign verify-attestation --type slsaprovenance \
  "${IMAGE}@${DIGEST}" \
  --certificate-identity-regexp 'https://github.com/sheakimran/.*' \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com

cosign tree "${IMAGE}@${DIGEST}"
gh attestation verify "oci://${IMAGE}@${DIGEST}" --repo sheakimran/devsecops-supply-chain
```

The identity regexp is intentionally narrow. A signature is only trusted if it was produced by this repository's release workflow at a tag; `--certificate-oidc-issuer` pins GitHub's OIDC issuer.

## Admission control

`policy/kyverno/verify/verify-images.yaml` verifies keyless signatures for `ghcr.io/sheakimran/*` before a Pod is admitted. Apply it only after the image is signed; otherwise the first deployment is denied.

```bash
kubectl apply -f policy/kyverno/validate/
kubectl apply -f policy/kyverno/verify/
kubectl apply -f kubernetes/deployment.yaml
```

Change the image namespace and identity subject when you fork the repository.

## Local validation

```bash
./scripts/validate.sh

# Individual gates
npm --prefix app test
npm --prefix app audit --omit=dev --audit-level=high
conftest test kubernetes/deployment.yaml --policy policy/conftest
kyverno apply policy/kyverno/validate --resource kubernetes/deployment.yaml
kubeconform -strict -ignore-missing-schemas -summary kubernetes/deployment.yaml
hadolint app/Dockerfile
trivy config --severity CRITICAL --exit-code 1 .
actionlint
shellcheck scripts/*.sh
```

## Validation performed

| Check | Result |
|---|---|
| `npm test` (6 tests) | pass |
| `npm audit --omit=dev --audit-level=high` | 0 vulnerabilities |
| Conftest on hardened Deployment | 102 checks, 0 failures |
| Conftest on insecure fixture | rejected (14 findings) |
| Kyverno on hardened manifests | 9 rules, 3 policies, 0 failures |
| Kyverno on insecure Pod | rejected (3 policy failures) |
| kubeconform | 6 resources valid, 0 invalid |
| hadolint | clean |
| Trivy config (CRITICAL) | 0 findings |
| actionlint | clean |
| shellcheck | clean |
| Docker image build | not run in this workspace (no Docker daemon) |
| Release workflow, signature, SBOM, SLSA | not executed here (no tag push / registry credentials) |

The static gates are real. The release and container-build rows are not claimed as executed; they require Docker and a GitHub remote.

## Security decisions

- **No long-lived signing key.** Cosign uses GitHub Actions OIDC and Sigstore's transparency log; the workflow only needs `id-token: write`.
- **No `latest` in production.** Kyverno rejects mutable tags and Conftest requires an explicit tag or digest.
- **Least privilege.** Workflow permissions are declared per job; the release job gets `packages: write`, `id-token: write`, `attestations: write`.
- **Distroless.** Smaller attack surface; the app runs as UID 65532 with a read-only root filesystem and all capabilities dropped.
- **Fail closed.** Trivy exits non-zero on critical config findings; Conftest and Kyverno failures block the PR.
- **Negative tests.** The insecure fixtures prove the policies actually reject bad manifests, not just accept the good one.

## Limitations

- The release workflow is real code but has not been executed in this workspace. Do not claim a signed artifact exists until you run it.
- The SLSA generator provides non-forgeable provenance for the pushed digest; it does not make the build hermetic or bit-for-bit reproducible.
- The Trivy gate scans CRITICAL config issues in CI and CRITICAL/HIGH image issues at release. It does not replace runtime detection or a CVE management process.
- The Kyverno `verifyImages` policy trusts a specific GitHub identity and image prefix. A fork must change both.
- No Kubernetes cluster is required to review the app or policies; a cluster is required to exercise admission.
- This is a portfolio demonstration, not a certified compliance control set.

## Interview walkthrough

**Situation:** images were built by hand and deployed with mutable tags; there was no evidence of what went into an image or who built it.
**Task:** make the artifact verifiable from source to admission and make policy failures block the pipeline.
**Action:** added dependency and config gates, a distroless non-root image, Syft SBOM, keyless Cosign signing, SLSA provenance, and Kyverno signature verification; added negative fixtures so the policies are tested.
**Result:** a reviewer can trace a digest to a workflow identity, an SBOM and a provenance statement, and a cluster can refuse an unsigned image.

## License

MIT. See LICENSE.
