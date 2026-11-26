import { defineConfig } from "vite";
import { tanstackStart } from "@tanstack/react-start/plugin/vite";
import netlify from "@netlify/vite-plugin-tanstack-start";
import { nitro } from "nitro/vite";
import viteReact from "@vitejs/plugin-react";
import tailwindcss from "@tailwindcss/vite";
import { fileURLToPath, URL } from "node:url";

// Use Nitro for local development and Vercel. Load Netlify's adapter only for
// production builds, so `npm run dev` doesn't need Netlify's global CLI config.
const isNetlifyBuild = process.env.NODE_ENV === "production" && !process.env.VERCEL;
const deploymentAdapter = isNetlifyBuild ? netlify() : nitro();

export default defineConfig({
  server: {
    port: 3000,
  },
  resolve: {
    alias: {
      "@": fileURLToPath(new URL("./src", import.meta.url)),
    },
  },
  plugins: [
    // Order: Start → deployment adapter → React → Tailwind
    tanstackStart(),
    deploymentAdapter,
    viteReact(),
    tailwindcss(),
  ],
  build: {
    chunkSizeWarningLimit: 1200,
  },
});
