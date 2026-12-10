import { readPreviewProvenance } from './preview-provenance.js';
const provenance = await readPreviewProvenance(process.env.PWA_BASE_URL,process.env);
if (!process.env.PWA_PREVIEW_BUILD_ID || provenance.buildId !== process.env.PWA_PREVIEW_BUILD_ID) {
  throw new Error('Preview changed since exact asset certification.');
}
console.log('Exact Preview provenance unchanged: '+provenance.sourceSha+' / '+provenance.buildId);
