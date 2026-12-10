import { describe, expect, it } from "vitest";
import { evidenceHref, evidenceLabel } from "./evidence";

const repo = "sathya-ravins/proofed-cv";

describe("evidenceHref", () => {
  it("links commits, runs and files to GitHub", () => {
    expect(evidenceHref({ kind: "commit", repo, sha: "441affa" })).toBe(`https://github.com/${repo}/commit/441affa`);
    expect(evidenceHref({ kind: "workflow-run", repo, runId: 123 })).toBe(`https://github.com/${repo}/actions/runs/123`);
    expect(evidenceHref({ kind: "file", repo, path: "docs/results/run 1.md" })).toBe(
      `https://github.com/${repo}/blob/main/docs/results/run%201.md`,
    );
  });

  it("passes plain URLs through", () => {
    expect(evidenceHref({ kind: "url", href: "https://example.org/a" })).toBe("https://example.org/a");
  });
});

describe("evidenceLabel", () => {
  it("shortens commit SHAs and shows URL hosts", () => {
    expect(evidenceLabel({ kind: "commit", repo, sha: "441affa0c1d2e3f4" })).toBe("commit 441affa");
    expect(evidenceLabel({ kind: "url", href: "https://www.liverpool.ac.uk/x" })).toBe("www.liverpool.ac.uk");
  });
});
