# Runbooks

## CI fails on tests

```bash
cd app
npm ci
npm test
```

Fix the test or the code. Do not merge with a skipped test unless the skip is justified and time-boxed.

## Dependency audit fails

```bash
npm --prefix app audit --omit=dev --audit-level=high
npm --prefix app audit fix
npm --prefix app test
```

If the fix requires a major upgrade, do it in a dedicated PR, run the full suite, and note the behavior change. If no fix exists, record a time-boxed exception with the CVE, exposure and compensating control.

## Conftest or Kyverno denies a manifest

Read the exact rule and path in the output. Common fixes:

| Message | Fix |
|---|---|
| runAsNonRoot | Set pod `securityContext.runAsNonRoot: true` |
| readOnlyRootFilesystem | Set it and mount writable paths as `emptyDir` |
| capabilities drop ALL | Add `capabilities.drop: [ALL]` |
| resources | Add CPU/memory requests and limits |
| liveness/readiness | Add both probes |
| latest tag | Use a version tag or digest |
| replicas | Run at least two replicas |

Do not weaken the policy to make a single manifest pass. Fix the manifest or add a scoped, expiring exception.

## Trivy finds a critical CVE

1. Identify the package, installed version and fixed version.
2. Confirm the vulnerable path is reachable in this app.
3. Update the base image or dependency, rebuild, and re-scan.
4. If no fix exists, document exposure and a compensating control; add a time-boxed ignore only with review.
5. Never publish an unsigned image as a workaround.

## Cosign signature verification fails

```bash
cosign tree "${IMAGE}@${DIGEST}"
cosign verify "${IMAGE}@${DIGEST}" \
  --certificate-identity-regexp 'https://github.com/sheakimran/.*' \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com
```

Check:

- Was the digest signed, or only the tag?
- Does the certificate identity match the repository and workflow?
- Is the issuer exactly `https://token.actions.githubusercontent.com`?
- Is Rekor reachable?
- Did the release job have `id-token: write`?

A verification failure is a stop sign, not a reason to add `--insecure-ignore-tlog`.

## SLSA or SBOM attestation fails

```bash
cosign verify-attestation --type slsaprovenance "${IMAGE}@${DIGEST}" \
  --certificate-identity-regexp 'https://github.com/sheakimran/.*' \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com
gh attestation verify "oci://${IMAGE}@${DIGEST}" --repo sheakimran/devsecops-supply-chain
```

Confirm the release workflow completed, the digest in the command matches the release log, and the attestation was pushed. Re-run the release workflow if the generator failed; do not hand-craft provenance.

## Kyverno denies a legitimate pod

```bash
kubectl get clusterpolicy
kubectl describe clusterpolicy verify-supply-chain-images
kubectl get policyreport -A
```

Check the image reference, the signer identity and registry connectivity. If the policy is correct and the image is not signed, sign it or deploy a signed digest. If the policy is wrong, fix the policy and test with `kyverno apply` before applying.

## Suspected compromised dependency

1. Freeze releases for the affected service.
2. Identify affected digests from the SBOMs and registry.
3. Revoke credentials the build could access; rotate registry and cloud tokens.
4. Remove or pin the dependency, rebuild from a clean runner, re-scan, re-sign.
5. Deploy the new digest and verify the signature and provenance.
6. Publish an incident note with the affected versions and the detection gap.

## Roll back a release

```bash
# Find the previous signed digest in the release log or registry
kubectl set image deployment/supply-chain \
  api="${IMAGE}@${PREVIOUS_DIGEST}" -n supply-chain
kubectl rollout status deployment/supply-chain -n supply-chain
```

Verify the previous digest's signature before rolling back. A rollback to an unsigned image is not a safe rollback.

## GitHub Actions permission failure

| Symptom | Likely cause | Fix |
|---|---|---|
| `403` pushing to GHCR | `packages: write` missing | Add it to the release job |
| `id-token` error | `id-token: write` missing | Add it to the signing job |
| Attestation rejected | `attestations: write` missing | Add it to the build job |
| Reusable workflow denied | Job-level permissions too broad/narrow | Match the generator's documented permissions |

## Incident note template

```text
Affected image/digest:
First bad and last good release:
Detection source:
Impact:
Containment:
Root cause:
Rebuild and re-sign evidence:
Action items (owner, due date):
```
