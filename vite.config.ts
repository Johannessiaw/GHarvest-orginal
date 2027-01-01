import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { defineConfig, type Plugin } from 'vite';
import react from '@vitejs/plugin-react';
import tailwindcss from '@tailwindcss/vite';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);

const kofiPersistenceShimPlugin: Plugin = {
  name: 'kofi-persistence-browser-shim',
  enforce: 'pre',
  resolveId(source, importer) {
    if (
      importer &&
      importer.replace(/\\/g, '/').includes('/ai,asr,tts/src/ai/') &&
      (source === './persistence.js' ||
        source === './persistence.ts' ||
        source === './persistence')
    ) {
      return path.resolve(__dirname, 'src/lib/browserPersistence.ts');
    }
    return null;
  },
};

export default defineConfig({
  plugins: [kofiPersistenceShimPlugin, react(), tailwindcss()],
  build: {
    rollupOptions: {
      output: {
        manualChunks(id) {
          if (id.includes('node_modules/react/') || id.includes('node_modules/react-dom/') || id.includes('node_modules/scheduler/')) {
            return 'react-vendor';
          }
          if (id.includes('node_modules/leaflet/')) {
            return 'leaflet';
          }
          if (id.includes('node_modules/lucide-react/')) {
            return 'lucide';
          }
          if (id.includes('/src/screens/staff/')) {
            return 'staff';
          }
          if (id.includes('/src/screens/transport/')) {
            return 'transport';
          }
          if (id.includes('/src/screens/marketplace/')) {
            return 'marketplace';
          }
          return undefined;
        },
      },
    },
  },
  resolve: {
    alias: [
      {
        find: /^onnxruntime-web$/,
        replacement: path.resolve(__dirname, 'node_modules/onnxruntime-web/dist/ort.min.mjs'),
      },
      {
        find: /^onnxruntime-web\/webgpu$/,
        replacement: path.resolve(__dirname, 'node_modules/onnxruntime-web/dist/ort.webgpu.min.mjs'),
      },
    ],
  },
  optimizeDeps: {
    exclude: ['onnxruntime-web'],
  },
  server: {
    host: '0.0.0.0',
    port: 3002,
    allowedHosts: true,
    headers: {
      'Cross-Origin-Opener-Policy': 'same-origin',
      'Cross-Origin-Embedder-Policy': 'credentialless',
    },
    proxy: {
      '/kasa-api': {
        target: 'http://127.0.0.1:3001',
        changeOrigin: true,
        ws: true,
        rewrite: (p) => p.replace(/^\/kasa-api/, ''),
      },
    },
    fs: {
      allow: [__dirname],
    },
  },
  preview: {
    host: '0.0.0.0',
    port: 3002,
    headers: {
      'Cross-Origin-Opener-Policy': 'same-origin',
      'Cross-Origin-Embedder-Policy': 'credentialless',
    },
  },
});
