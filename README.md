# proofed-cv

A static CV site where every claim links to the evidence that backs it, served from AWS and built entirely by Terraform.

**Status:** built and tested locally; not deployed (no AWS account yet). The design,
library choices, code walkthrough and recorded results are in
[docs/study-guide.pdf](docs/study-guide.pdf) and [docs/spec.yaml](docs/spec.yaml).

## Running locally

Needs Node 22.12 or later.

```bash
npm ci
npm run dev        # http://localhost:4321
npm run build      # static output in dist/
npm test           # unit tests (Vitest)
npm run lint && npm run typecheck
```

CV content lives in `src/content/entries/`, one Markdown file per role, project or
degree. Each claim carries a list of evidence pointers (a commit, a CI run, a file in a
repo, or a URL); the schema is in `src/content.config.ts`.

The build checks those pointers. `PROOFS_CHECK` sets how hard:

| Mode | Where | What fails the build |
|------|-------|----------------------|
| `offline` (default) | local | a claim with no evidence and no `pending` reason |
| `online` | CI on every push | as above, plus any pointer that does not resolve, or a cited CI run that did not succeed |
| `strict` | deploy | as above, plus any `pending` claim |

```bash
PROOFS_CHECK=online GITHUB_TOKEN=$(gh auth token) npm run build
```

The token is needed while the repo is private. See
[ADR 0004](docs/decisions/0004-proof-check-in-the-page-build.md).

### Visitor counter Lambda

Needs [uv](https://docs.astral.sh/uv/). Tests run against moto, so no AWS account.

```bash
uv sync
uv run pytest --cov
uv run ruff check . && uv run mypy
```

### Infrastructure

Terraform in `infra/` describes the bucket, CloudFront distribution, certificate and
DNS. It has not been applied: there is no AWS account yet. The checks below need no
credentials.

```bash
cd infra
terraform init -backend=false
terraform validate
terraform test     # plans against a mocked AWS provider and checks security settings
```

See [docs/architecture.md](docs/architecture.md) for how the pieces fit, and
[docs/decisions/](docs/decisions/) for the choices behind them.

## Deploying

Nothing has been deployed yet. Once an AWS account exists:

1. `cd infra`, copy `terraform.tfvars.example` to `terraform.tfvars` and set
   `alert_email` (and `domain_name` if there is one), then `terraform apply`.
2. In GitHub, create the `production` environment with a required reviewer.
3. Add repository variables from `terraform output`: `AWS_DEPLOY_ROLE_ARN`,
   `SITE_BUCKET`, `DISTRIBUTION_ID`, and `SITE_URL`.
4. In the Billing console, activate `project` as a cost allocation tag, or the cost
   receipt will always show $0.00.
5. The next green CI run on `main` starts the deploy job, which waits for
   approval. It assumes the deploy role through OIDC; no AWS keys are stored.

See [ADR 0005](docs/decisions/0005-deploy-with-github-oidc.md).

## Known issues

- The visitor counter's page widget is on branch `wip/visit-counter-widget`, not
  `main`. With Astro 7.4.14, any processed `<script>` in a component makes
  `astro build` fail with "Cannot find the built path for
  ...?astro&type=script&index=0&lang.ts". A one-page project with a single
  `<script>console.log(1)</script>` reproduces it. It is not the Node version (fails
  on 22.24 and 26.15) or Vite 8.4.2 (fails on 8.4.0 too). Next step: try Astro 7.5
  once it has a patch release, or report it upstream with the minimal reproduction.

## What I learned

### Technical

### Design decisions I'd revisit

### What surprised me
