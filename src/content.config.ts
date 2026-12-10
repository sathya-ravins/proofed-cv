import { defineCollection } from "astro:content";
import { glob } from "astro/loaders";
import { z } from "astro/zod";

const yearMonth = z.string().regex(/^\d{4}-(0[1-9]|1[0-2])$/, "use YYYY-MM");

// Evidence is a pointer, not prose: the proof-links step resolves each one
// against GitHub or the repo and fails the build if it does not exist.
const evidence = z.discriminatedUnion("kind", [
  z.object({ kind: z.literal("commit"), repo: z.string(), sha: z.string().regex(/^[0-9a-f]{7,40}$/) }),
  z.object({ kind: z.literal("workflow-run"), repo: z.string(), runId: z.number().int().positive() }),
  z.object({ kind: z.literal("file"), repo: z.string(), path: z.string() }),
  z.object({ kind: z.literal("url"), href: z.url() }),
]);

// A claim with no evidence must say why in `pending`. The page shows that
// reason next to the claim, and a strict build (the deploy) rejects it.
const claim = z.object({
  text: z.string(),
  evidence: z.array(evidence).default([]),
  pending: z.string().min(10).optional(),
});

const entries = defineCollection({
  loader: glob({ pattern: "**/*.md", base: "./src/content/entries" }),
  schema: z
    .object({
      section: z.enum(["experience", "projects", "education"]),
      title: z.string(),
      organisation: z.string().optional(),
      start: yearMonth.optional(),
      end: z.union([yearMonth, z.literal("present")]).optional(),
      claims: z.array(claim).min(1),
    })
    .refine((entry) => !entry.end || entry.start, { message: "end needs a start", path: ["end"] }),
});

export const collections = { entries };
