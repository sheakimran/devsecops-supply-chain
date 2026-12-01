# Security policy

This is a portfolio project, not a production service. If you find a vulnerability in the demonstration app or pipeline, open a private security advisory on GitHub rather than a public issue.

## Scope

- The Express app and its dependencies.
- The GitHub Actions workflows and their permissions.
- The Dockerfile and base image choice.
- The Kyverno and Conftest policies.

## Reporting

Use GitHub's **Report a vulnerability** flow on the repository. Include reproduction steps, affected version and impact. Do not include secrets or personal data.

## Response

This project is maintained on a best-effort basis. There is no SLA. Accepted fixes are released as a new signed image and a new tag.

## Supply-chain verification

See [docs/supply-chain.md](docs/supply-chain.md) for signature, SBOM and provenance verification commands.
