const workerSuffix = '-simplelife-inbox-p2-preview.robvg9.workers.dev';
const shaPattern = /^[a-f0-9]{40}$/;
const uuidPattern = /^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/i;

export function branchPreviewUrl(branch) {
  // Fail closed for names whose provider slug cannot be derived unambiguously.
  if (typeof branch !== 'string' || !/^[a-z0-9]+(?:-[a-z0-9]+)*$/.test(branch) ||
      branch.length + workerSuffix.split('.')[0].length > 63) return null;
  return 'https://' + branch + workerSuffix;
}

export function validateProvenance(provenance, env) {
  if (!shaPattern.test(env.EXPECTED_PREVIEW_HEAD || '') ||
      provenance?.sourceSha !== env.EXPECTED_PREVIEW_HEAD ||
      provenance?.branch !== env.EXPECTED_PREVIEW_BRANCH ||
      !uuidPattern.test(provenance?.buildId || '')) {
    throw new Error('Cloudflare Preview provenance does not match exact PR source and branch.');
  }
  return provenance;
}

export async function readPreviewProvenance(url, env, fetcher = fetch) {
  const base = new URL(url);
  if (base.protocol !== 'https:' || !base.hostname.endsWith(workerSuffix) ||
      base.username || base.password || base.port) throw new Error('Untrusted Preview origin.');
  const marker = new URL('/preview-provenance.json', base);
  marker.searchParams.set('ci_check', String(Date.now()));
  const response = await fetcher(marker, {cache:'no-store',redirect:'error',signal:AbortSignal.timeout(8000)});
  if (!response.ok || !/no-store/i.test(response.headers.get('cache-control') || '')) {
    throw new Error('Preview provenance unavailable or cache policy incorrect.');
  }
  return validateProvenance(await response.json(),env);
}

export function providerCheckMatches(check, provenance, env) {
  const id = provenance?.buildId;
  if (!uuidPattern.test(id || '') || check?.app?.slug !== 'cloudflare-workers-and-pages' ||
      check?.name !== 'Workers Builds: simplelife-inbox-p2-preview' ||
      check?.head_sha !== env.EXPECTED_PREVIEW_HEAD || check?.status !== 'completed' ||
      check?.conclusion !== 'success' || check?.external_id !== id) return false;
  try {
    const url = new URL(check.details_url);
    const expectedPath = '/8146f4242cfc2ac9c1f89aa44e7b823d/workers/services/view/simplelife-inbox-p2-preview/production/previews/' + env.EXPECTED_PREVIEW_BRANCH + '/builds/' + id;
    return url.origin === 'https://dash.cloudflare.com' && url.pathname === expectedPath;
  } catch {return false;}
}

export async function findAttestedBranchPreview(env, fetcher = fetch) {
  const url = branchPreviewUrl(env.EXPECTED_PREVIEW_BRANCH);
  if (!url || !shaPattern.test(env.EXPECTED_PREVIEW_HEAD || '')) return null;
  const provenance = await readPreviewProvenance(url,env,fetcher);
  const response = await fetcher('https://api.github.com/repos/'+env.GITHUB_REPOSITORY+'/commits/'+env.EXPECTED_PREVIEW_HEAD+'/check-runs?per_page=100', {
    headers:{authorization:'Bearer '+env.GH_TOKEN,accept:'application/vnd.github+json','x-github-api-version':'2022-11-28'},
    signal:AbortSignal.timeout(10000),
  });
  if (!response.ok) throw new Error('GitHub provider check lookup returned HTTP '+response.status);
  const checks = (await response.json()).check_runs || [];
  if (!checks.some(check => providerCheckMatches(check,provenance,env))) throw new Error('Branch Preview has no matching successful official Cloudflare build check.');
  return {url,commitHash:provenance.sourceSha,buildId:provenance.buildId};
}
