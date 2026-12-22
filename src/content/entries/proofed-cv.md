---
section: projects
title: proofed-cv
organisation: Personal project
start: 2026-12
end: present
claims:
  - text: "Static CV site built with Astro; the visit counter is its only client-side JavaScript."
    evidence:
      - kind: file
        repo: sathya-ravins/proofed-cv
        path: astro.config.mjs
  - text: "Terraform for a private S3 origin behind CloudFront with Origin Access Control, checked by terraform test against a mocked AWS provider in CI."
    evidence:
      - kind: commit
        repo: sathya-ravins/proofed-cv
        sha: 9e1c372
      - kind: workflow-run
        repo: sathya-ravins/proofed-cv
        runId: 48670822926
  - text: "Visitor counter on Lambda and DynamoDB that counts each visit with one atomic update, so simultaneous visits are not lost."
    evidence:
      - kind: commit
        repo: sathya-ravins/proofed-cv
        sha: 73478ec
      - kind: file
        repo: sathya-ravins/proofed-cv
        path: lambdas/counter/handler.py
---
