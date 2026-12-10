# Local build and test run, 2026-12-10

Commit `c5ca39d` on main (after the cost receipt milestone). macOS, Node 26.15,
Python 3.12.16, Terraform 1.17.3. Nothing was deployed; there are no latency or
cost figures yet.

## Static build (`npm run build`, `PROOFS_CHECK=offline`)

| File | Bytes |
|------|-------|
| `dist/index.html` | 3,588 (1,248 gzipped) |
| `dist/404.html` | 651 |
| `dist/_astro/index.*.css` | 1,900 |
| `dist/_astro/Base.*.css` | 1,294 |
| `dist/_astro/404.*.css` | 238 |
| JavaScript files in `dist/` | 0 |

## Tests

| Suite | Result |
|-------|--------|
| Vitest (`src/lib`) | 17 passed |
| pytest with moto and Stubber (`lambdas/`) | 15 passed, 100% line coverage of 67 statements |
| `terraform test` (mocked AWS provider) | 8 runs passed |

## CI on GitHub Actions for the same commit

| Workflow | Run ID | Result |
|----------|--------|--------|
| ci (lint, typecheck, tests, build with `PROOFS_CHECK=online`) | 48672553209 | success |
| security (gitleaks, trivy, semgrep) | 48672553201 | success |
| terraform (fmt, validate, test, tflint) | 48672553285 | success |
