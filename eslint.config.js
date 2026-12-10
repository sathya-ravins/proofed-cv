import js from "@eslint/js";
import astro from "eslint-plugin-astro";
import { defineConfig } from "eslint/config";
import tseslint from "typescript-eslint";

export default defineConfig(
  { ignores: ["dist/", ".astro/", "node_modules/", "infra/", ".venv/"] },
  js.configs.recommended,
  tseslint.configs.strict,
  astro.configs.recommended,
);
