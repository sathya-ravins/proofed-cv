export type Evidence =
  | { kind: "commit"; repo: string; sha: string }
  | { kind: "workflow-run"; repo: string; runId: number }
  | { kind: "file"; repo: string; path: string }
  | { kind: "url"; href: string };

const GITHUB = "https://github.com";

export function evidenceHref(item: Evidence): string {
  switch (item.kind) {
    case "commit":
      return `${GITHUB}/${item.repo}/commit/${item.sha}`;
    case "workflow-run":
      return `${GITHUB}/${item.repo}/actions/runs/${item.runId}`;
    case "file":
      return `${GITHUB}/${item.repo}/blob/main/${item.path.split("/").map(encodeURIComponent).join("/")}`;
    case "url":
      return item.href;
  }
}

/** Short visible label; the full target is in the link's accessible name. */
export function evidenceLabel(item: Evidence): string {
  switch (item.kind) {
    case "commit":
      return `commit ${item.sha.slice(0, 7)}`;
    case "workflow-run":
      return `CI run ${item.runId}`;
    case "file":
      return item.path;
    case "url":
      return new URL(item.href).hostname;
  }
}
