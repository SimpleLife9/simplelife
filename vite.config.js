import { defineConfig } from 'vite';

const crossOriginIsolationHeaders = {
  'Cross-Origin-Opener-Policy': 'same-origin',
  'Cross-Origin-Embedder-Policy': 'credentialless',
};

function appShellPrecacheManifest() {
  return {
    name: 'simplelife-app-shell-precache-manifest',
    apply: 'build',
    generateBundle(_options, bundle) {
      const assets = Object.keys(bundle)
        .filter((fileName) => fileName !== 'precache-manifest.json'
          && fileName !== 'sw.js'
          && !fileName.endsWith('.map'))
        .map((fileName) => '/' + fileName);

      this.emitFile({
        type: 'asset',
        fileName: 'precache-manifest.json',
        source: JSON.stringify({ version: 1, assets }, null, 2),
      });

      // Only Cloudflare Workers Builds emits this provider provenance marker.
      // Never include credentials, and keep it out of the PWA precache.
      if (process.env.WORKERS_CI === '1') {
        const sourceSha = process.env.WORKERS_CI_COMMIT_SHA;
        const buildId = process.env.WORKERS_CI_BUILD_UUID;
        const branch = process.env.WORKERS_CI_BRANCH;
        if (!/^[a-f0-9]{40}$/.test(sourceSha || '') ||
            !/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/i.test(buildId || '') ||
            !branch) throw new Error('Missing Cloudflare Workers Builds provenance');
        this.emitFile({type:'asset',fileName:'preview-provenance.json',source:JSON.stringify({sourceSha,buildId,branch})});
      }
    },
  };
}

export default defineConfig({
  // Cloudflare's Workers Builds initializer injects its plugin here.
  // Keep the local build plugin alongside that deployment integration.
  plugins: [appShellPrecacheManifest()],
  server: {
    host: '0.0.0.0',
    port: 5173,
    strictPort: true,
    headers: crossOriginIsolationHeaders,
  },
  preview: {
    headers: crossOriginIsolationHeaders,
  },
  build: {
    target: 'es2022',
    sourcemap: false,
  },
});
