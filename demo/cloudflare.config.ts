import { defineConfig } from "cf/config";

export default defineConfig({
  worker: {
    name: "dioxus-schemaform-demo",
    compatibilityDate: "2026-07-14",
    workersDev: true,
    previewUrls: true,
    domains: ["schemaform-demo.dioxus.cc"],
    assets: {
      notFoundHandling: "single-page-application",
    },
  },
});
