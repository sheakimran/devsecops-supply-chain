# Architecture

## Stages and trust boundaries

```text
Developer workstation
  │ git push / pull request
  ▼
GitHub PR ──> CI (untrusted pull-request code, read-only token)
  │              ├─ npm test + audit
  │              ├─ Conftest + Kyverno + kubeconform
  │              └─ hadolint + Trivy config + actionlint
  │
  │ merge + tag
  ▼
GitHub Release workflow (trusted branch/tag, OIDC identity)
  ├─ build and push by digest
  ├─ Trivy image scan
  ├─ Syft SPDX SBOM
  ├─ Cosign keyless signature
  ├─ GitHub SBOM attestation
  └─ SLSA provenance
  │
  ▼
ghcr.io (immutable digest)
  │
  ▼
Kyverno admission (verify signature + identity)
  │
  ▼
Kubernetes Pod
```

## Why these boundaries

| Boundary | Risk | Control |
|---|---|---|
| Pull request code | A contributor can change tests or policies | CI runs with `contents: read`; release only runs on tags |
| Dependency graph | A malicious or vulnerable package | Lockfile, `npm ci`, audit gate, Dependabot, SBOM |
| Build environment | A compromised runner could alter the image | GitHub-hosted runner, OIDC-bound signature, SLSA provenance |
| Registry | A tag can be moved | Sign and attest the digest, deploy by digest |
| Admission | An unsigned image could run | Kyverno `verifyImages` with keyless identity and Rekor |
| Runtime | A container escape | Non-root, read-only root, no capabilities, seccomp, NetworkPolicy |

## Image design

```dockerfile
FROM node:22-bookworm-slim AS deps
RUN npm ci --omit=dev

FROM gcr.io/distroless/nodejs22-debian12:nonroot
COPY --from=deps /app/node_modules ./node_modules
USER 65532:65532
CMD ["src/server.js"]
```

- The build stage has npm; the runtime stage has only Node and the application.
- Distroless has no shell, package manager or curl. The health check is a small Node script executed by the Node binary.
- `USER 65532` is the distroless non-root user; the Kubernetes manifest repeats the UID/GID and sets `runAsNonRoot`.
- The root filesystem is read-only in Kubernetes; an `emptyDir` at `/tmp` is the only writable path.

## Permissions

| Job | `contents` | `packages` | `id-token` | `attestations` | Why |
|---|---|---|---|---|---|
| CI | read | - | - | - | Build and test only |
| Release build | read | write | write | write | Push, sign, attest |
| SLSA provenance | read | write | write | - | Generator needs registry access |

No job uses `write-all`. The release workflow is triggered only by `v*` tags.

## Artifact flow

1. `docker/build-push-action` pushes the image and returns a digest.
2. Trivy scans that digest, not a mutable tag.
3. Syft reads the digest and writes SPDX JSON.
4. Cosign signs the digest with a short-lived OIDC certificate.
5. `actions/attest-sbom` binds the SBOM to the digest as a GitHub attestation.
6. The SLSA generator creates a provenance statement for the digest.
7. Kyverno verifies the signature and identity at admission and mutates the Pod to the digest.

## Failure modes

| Failure | Effect | Recovery |
|---|---|---|
| Test or audit fails | PR blocked | Fix the code/dependency; do not waive silently |
| Policy fails | PR blocked | Fix the manifest; add an expiring exception only with review |
| Trivy finds a critical image CVE | Release job fails after push | Patch or rebuild on a fixed base; the unsigned image is not admitted |
| Cosign signing fails | No signature | Re-run with `id-token: write`; check OIDC and Rekor availability |
| SLSA generator fails | No provenance | Re-run; check registry credentials and digest |
| Kyverno cannot reach registry | Pod denied | Fix registry credentials/network; do not disable verification |
| Wrong identity in policy | Legitimate image denied | Correct the subject/issuer; test with `cosign verify` |

## Deliberate non-goals

- No Kubernetes cluster or CNI is installed by this repository; project 01 covers the platform.
- No runtime admission webhook is deployed automatically; the policy is applied explicitly.
- No private registry or cloud KMS; keyless signing avoids key management for the demo.
- No multi-arch build; add `platforms: linux/amd64,linux/arm64` and QEMU if needed.
