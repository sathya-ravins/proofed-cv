const MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];

function formatYearMonth(value: string): string {
  const [year, month] = value.split("-");
  return `${MONTHS[Number(month) - 1]} ${year}`;
}

/** "Sep 2025 – present", "Mar 2024", or "" when the entry has no dates. */
export function formatPeriod(start?: string, end?: string): string {
  if (!start) return "";
  if (!end || end === start) return formatYearMonth(start);
  const endLabel = end === "present" ? "present" : formatYearMonth(end);
  return `${formatYearMonth(start)} – ${endLabel}`;
}

interface Dated {
  start?: string | undefined;
  end?: string | undefined;
}

/** Newest first; ongoing entries lead, undated entries go last. */
export function byRecency(a: Dated, b: Dated): number {
  const key = (entry: Dated) => (entry.end === "present" ? "9999-99" : (entry.end ?? entry.start ?? ""));
  return key(b).localeCompare(key(a));
}
