// @ts-check
import { defineConfig } from "astro/config";

export default defineConfig({
  // Replaced by the real domain once Route 53 is set up; used for canonical URLs.
  site: "https://example.invalid",
  build: {
    // Keep CSS in one external file so CloudFront can cache it separately from HTML.
    inlineStylesheets: "never",
  },
  vite: {
    // Astro inlines small scripts, which the site's Content-Security-Policy blocks.
    build: { assetsInlineLimit: 0 },
  },
});
