import { describe, expect, it, vi } from "vitest";
import { loadVisits, type VisitStore } from "./visits";

function memoryStore(): VisitStore {
  const values = new Map<string, string>();
  return { getItem: (key) => values.get(key) ?? null, setItem: (key, value) => void values.set(key, value) };
}

const fakeFetch = (status: number, body: unknown) =>
  vi.fn<typeof fetch>(() => Promise.resolve(new Response(JSON.stringify(body), { status })));

describe("loadVisits", () => {
  it("posts on the first view of a session, then only reads", async () => {
    const fetchFn = fakeFetch(200, { visits: 11 });
    const store = memoryStore();

    expect(await loadVisits(fetchFn, store)).toBe(11);
    expect(await loadVisits(fetchFn, store)).toBe(11);

    expect(fetchFn.mock.calls.map(([, init]) => init?.method ?? "GET")).toEqual(["POST", "GET"]);
  });

  it("sends the empty-body hash that CloudFront OAC needs for POST", async () => {
    const fetchFn = fakeFetch(200, { visits: 1 });
    await loadVisits(fetchFn, memoryStore());
    const headers = fetchFn.mock.calls[0]?.[1]?.headers as Record<string, string>;
    expect(headers["x-amz-content-sha256"]).toMatch(/^e3b0c442/);
  });

  it("does not mark the session as counted when the API fails", async () => {
    const store = memoryStore();
    await expect(loadVisits(fakeFetch(503, { error: "unavailable" }), store)).rejects.toThrow("503");
    expect(store.getItem("proofed-cv:counted")).toBeNull();
  });
});
