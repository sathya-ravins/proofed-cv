import { describe, expect, it, vi } from "vitest";
import { checkEvidence, formatProblems, verifyProofs, type Claim, type ProofOptions } from "./proofs";

const repo = "sathya-ravins/proofed-cv";

/** Fake fetch that answers by URL; anything unlisted is a 404. */
function fakeFetch(routes: Record<string, { status: number; body?: unknown }>) {
  return vi.fn<typeof fetch>((input) => {
    const route = routes[String(input)] ?? { status: 404 };
    return Promise.resolve(new Response(JSON.stringify(route.body ?? {}), { status: route.status }));
  });
}

const options = (mode: ProofOptions["mode"], fetchFn = fakeFetch({})): ProofOptions => ({ mode, fetchFn });

describe("verifyProofs offline", () => {
  it("rejects a claim with neither evidence nor a pending reason", async () => {
    const problems = await verifyProofs([{ text: "Did a thing", evidence: [] }], options("offline"));
    expect(problems).toEqual([{ claim: "Did a thing", problem: "no evidence and no pending reason" }]);
  });

  it("accepts a pending claim and never calls the network", async () => {
    const fetchFn = fakeFetch({});
    const claims: Claim[] = [
      { text: "Pending", evidence: [], pending: "repository not public yet" },
      { text: "Backed", evidence: [{ kind: "commit", repo, sha: "9ac51ea" }] },
    ];
    expect(await verifyProofs(claims, options("offline", fetchFn))).toEqual([]);
    expect(fetchFn).not.toHaveBeenCalled();
  });
});

describe("verifyProofs online", () => {
  it("reports evidence that does not resolve, once per citing claim", async () => {
    const missing = { kind: "commit", repo, sha: "deadbee" } as const;
    const claims: Claim[] = [
      { text: "First", evidence: [missing] },
      { text: "Second", evidence: [missing] },
    ];
    const fetchFn = fakeFetch({});
    const problems = await verifyProofs(claims, options("online", fetchFn));

    expect(fetchFn).toHaveBeenCalledTimes(1);
    expect(problems.map((problem) => problem.claim)).toEqual(["First", "Second"]);
    expect(problems[0]?.problem).toBe(`commit not found: /repos/${repo}/commits/deadbee`);
  });

  it("passes when every pointer resolves", async () => {
    const fetchFn = fakeFetch({
      [`https://api.github.com/repos/${repo}/contents/infra/site.tf`]: { status: 200 },
      "https://example.org/talk": { status: 200 },
    });
    const claims: Claim[] = [
      {
        text: "Backed twice",
        evidence: [
          { kind: "file", repo, path: "infra/site.tf" },
          { kind: "url", href: "https://example.org/talk" },
        ],
      },
    ];
    expect(await verifyProofs(claims, options("online", fetchFn))).toEqual([]);
  });

  it("strict mode rejects pending claims", async () => {
    const claims: Claim[] = [{ text: "Later", evidence: [], pending: "dissertation not published" }];
    expect(await verifyProofs(claims, options("online"))).toEqual([]);
    expect(await verifyProofs(claims, options("strict"))).toEqual([
      { claim: "Later", problem: "evidence pending: dissertation not published" },
    ]);
  });
});

describe("checkEvidence", () => {
  const run = { kind: "workflow-run", repo, runId: 42 } as const;
  const runUrl = `https://api.github.com/repos/${repo}/actions/runs/42`;

  it("only accepts workflow runs that succeeded", async () => {
    const failed = fakeFetch({ [runUrl]: { status: 200, body: { conclusion: "failure" } } });
    const passed = fakeFetch({ [runUrl]: { status: 200, body: { conclusion: "success" } } });
    expect(await checkEvidence(run, options("online", failed))).toBe("workflow run 42 concluded failure");
    expect(await checkEvidence(run, options("online", passed))).toBeNull();
  });

  it("sends the token only when one is given", async () => {
    const fetchFn = fakeFetch({ [runUrl]: { status: 200, body: { conclusion: "success" } } });
    await checkEvidence(run, { mode: "online", fetchFn, githubToken: "t0ken" });
    await checkEvidence(run, { mode: "online", fetchFn });
    const auth = fetchFn.mock.calls.map(([, init]) => (init?.headers as Record<string, string>)["authorization"]);
    expect(auth).toEqual(["Bearer t0ken", undefined]);
  });

  it("reports rate limits and server errors distinctly from missing evidence", async () => {
    const limited = fakeFetch({ [runUrl]: { status: 403 } });
    expect(await checkEvidence(run, options("online", limited))).toBe(
      `GitHub API 403 for /repos/${repo}/actions/runs/42`,
    );
  });
});

describe("formatProblems", () => {
  it("lists one problem per line", () => {
    expect(formatProblems([{ claim: "A", problem: "x" }, { claim: "B", problem: "y" }])).toBe('- "A": x\n- "B": y');
  });
});
