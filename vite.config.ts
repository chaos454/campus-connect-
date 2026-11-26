import { defineConfig } from "vite";
import { tanstackStart } from "@tanstack/react-start/plugin/vite";
import netlify from "@netlify/vite-plugin-tanstack-start";
import { nitro } from "nitro/vite";
import viteReact from "@vitejs/plugin-react";
import tailwindcss from "@tailwindcss/vite";
import { fileURLToPath, URL } from "node:url";

// Use Nitro for local development and Vercel. Load Netlify only for its build,
// so local `npm run dev` never reads or writes Netlify's global account config.
export default defineConfig(({ command }) => {
  const deploymentAdapter = command === "build" && !process.env.VERCEL ? netlify() : nitro();

  return {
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
  };
});
