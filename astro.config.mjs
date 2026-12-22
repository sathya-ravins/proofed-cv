// @ts-check
import process from "node:process";
import { defineConfig } from "astro/config";

// GitHub Pages serves the site under the repository name; CloudFront serves it at the root.
const onPages = process.env["DEPLOY_TARGET"] === "pages";

export default defineConfig({
  // example.invalid is replaced by the real domain once Route 53 is set up.
  site: onPages ? "https://sathya-ravins.github.io" : "https://example.invalid",
  base: onPages ? "/proofed-cv/" : "/",
  build: {
    // Keep CSS in one external file so CloudFront can cache it separately from HTML.
    inlineStylesheets: "never",
  },
  vite: {
    // Astro inlines small scripts, which the site's Content-Security-Policy blocks.
    build: { assetsInlineLimit: 0 },
  },
});
