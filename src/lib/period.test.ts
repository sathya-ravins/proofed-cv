import { describe, expect, it } from "vitest";
import { byRecency, formatPeriod } from "./period";

describe("formatPeriod", () => {
  it("formats a closed range", () => {
    expect(formatPeriod("2023-09", "2024-06")).toBe("Sep 2023 – Jun 2024");
  });

  it("keeps ongoing entries open", () => {
    expect(formatPeriod("2025-01", "present")).toBe("Jan 2025 – present");
  });

  it("collapses a single month", () => {
    expect(formatPeriod("2024-03")).toBe("Mar 2024");
    expect(formatPeriod("2024-03", "2024-03")).toBe("Mar 2024");
  });

  it("returns an empty label for undated entries", () => {
    expect(formatPeriod()).toBe("");
  });
});

describe("byRecency", () => {
  it("puts ongoing first, then latest end date, then undated", () => {
    const entries = [
      { id: "old", start: "2019-01", end: "2020-01" },
      { id: "undated" },
      { id: "current", start: "2018-01", end: "present" },
      { id: "recent", start: "2022-01", end: "2023-05" },
    ];
    expect(entries.sort(byRecency).map((entry) => entry.id)).toEqual(["current", "recent", "old", "undated"]);
  });
});
