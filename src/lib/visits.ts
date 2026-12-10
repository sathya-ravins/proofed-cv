// SHA-256 of an empty body. CloudFront's Origin Access Control signs requests to
// Lambda function URLs but does not hash request bodies, so a POST has to carry
// the payload hash itself or the signature check fails.
const EMPTY_BODY_SHA256 = "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855";

export interface VisitStore {
  getItem(key: string): string | null;
  setItem(key: string, value: string): void;
}

const COUNTED_KEY = "proofed-cv:counted";

/**
 * Counts the first page view in a browser session and only reads the total
 * after that, so reloading the page does not inflate the number.
 */
export async function loadVisits(fetchFn: typeof fetch, store: VisitStore): Promise<number> {
  const alreadyCounted = store.getItem(COUNTED_KEY) === "1";
  const response = alreadyCounted
    ? await fetchFn("/api/visits")
    : await fetchFn("/api/visits", { method: "POST", headers: { "x-amz-content-sha256": EMPTY_BODY_SHA256 } });
  if (!response.ok) throw new Error(`visit counter returned ${response.status}`);
  const body = (await response.json()) as { visits: number };
  if (!alreadyCounted) store.setItem(COUNTED_KEY, "1");
  return body.visits;
}
