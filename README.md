# proofed-cv

A static CV site where every claim links to the evidence that backs it, served from AWS and built entirely by Terraform.

**Status:** in progress. The design, library choices and build path are in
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

## What I learned

### Technical

### Design decisions I'd revisit

### What surprised me
