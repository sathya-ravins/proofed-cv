import type { Evidence } from "./evidence";

export interface Claim {
  text: string;
  evidence: Evidence[];
  pending?: string | undefined;
}

export interface ProofProblem {
  claim: string;
  problem: string;
}

export type ProofMode = "offline" | "online" | "strict";

export interface ProofOptions {
  mode: ProofMode;
  fetchFn: typeof fetch;
  githubToken?: string | undefined;
}

/**
 * "offline": every claim needs evidence or a pending reason.
 * "online": as offline, and every evidence pointer must resolve.
 * "strict": as online, and pending claims are rejected (used for deploys).
 */
export async function verifyProofs(claims: Claim[], options: ProofOptions): Promise<ProofProblem[]> {
  const problems: ProofProblem[] = [];

  for (const claim of claims) {
    if (claim.evidence.length === 0 && !claim.pending) {
      problems.push({ claim: claim.text, problem: "no evidence and no pending reason" });
    }
    if (claim.pending && options.mode === "strict") {
      problems.push({ claim: claim.text, problem: `evidence pending: ${claim.pending}` });
    }
  }

  if (options.mode === "offline") return problems;

  // Several claims can cite the same commit or file; check each pointer once.
  const unique = new Map<string, { item: Evidence; claims: string[] }>();
  for (const claim of claims) {
    for (const item of claim.evidence) {
      const key = JSON.stringify(item);
      const seen = unique.get(key) ?? { item, claims: [] };
      seen.claims.push(claim.text);
      unique.set(key, seen);
    }
  }

  const checks = [...unique.values()].map(async ({ item, claims: citing }) => {
    const problem = await checkEvidence(item, options);
    return problem ? citing.map((claim) => ({ claim, problem })) : [];
  });
  for (const found of await Promise.all(checks)) problems.push(...found);

  return problems;
}

const GITHUB_API = "https://api.github.com";

function githubPath(item: Exclude<Evidence, { kind: "url" }>): string {
  switch (item.kind) {
    case "commit":
      return `/repos/${item.repo}/commits/${item.sha}`;
    case "workflow-run":
      return `/repos/${item.repo}/actions/runs/${item.runId}`;
    case "file":
      return `/repos/${item.repo}/contents/${item.path.split("/").map(encodeURIComponent).join("/")}`;
  }
}

/** Returns a description of what is wrong, or null when the evidence resolves. */
export async function checkEvidence(item: Evidence, options: ProofOptions): Promise<string | null> {
  if (item.kind === "url") {
    const response = await options.fetchFn(item.href, { method: "HEAD", redirect: "follow" });
    return response.ok ? null : `${item.href} returned ${response.status}`;
  }

  const headers: Record<string, string> = {
    accept: "application/vnd.github+json",
    "x-github-api-version": "2022-11-28",
  };
  if (options.githubToken) headers["authorization"] = `Bearer ${options.githubToken}`;

  const path = githubPath(item);
  const response = await options.fetchFn(`${GITHUB_API}${path}`, { headers });
  if (response.status === 404) return `${item.kind} not found: ${path}`;
  if (!response.ok) return `GitHub API ${response.status} for ${path}`;

  if (item.kind === "workflow-run") {
    // A run that failed is evidence against the claim, not for it.
    const run = (await response.json()) as { conclusion: string | null };
    if (run.conclusion !== "success") return `workflow run ${item.runId} concluded ${run.conclusion ?? "pending"}`;
  }
  return null;
}

export function formatProblems(problems: ProofProblem[]): string {
  return problems.map(({ claim, problem }) => `- "${claim}": ${problem}`).join("\n");
}
