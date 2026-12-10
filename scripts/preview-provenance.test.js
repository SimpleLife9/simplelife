import { test } from 'node:test';
import assert from 'node:assert/strict';
import { branchPreviewUrl,validateProvenance,providerCheckMatches,findAttestedBranchPreview,readPreviewProvenance } from './preview-provenance.js';
const env={EXPECTED_PREVIEW_HEAD:'a'.repeat(40),EXPECTED_PREVIEW_BRANCH:'phase8-shared-spaces-20261210',GITHUB_REPOSITORY:'SimpleLife9/simplelife',GH_TOKEN:'test'};
const marker={sourceSha:env.EXPECTED_PREVIEW_HEAD,branch:env.EXPECTED_PREVIEW_BRANCH,buildId:'12345678-1234-1234-1234-123456789abc'};
const check={app:{slug:'cloudflare-workers-and-pages'},name:'Workers Builds: simplelife-inbox-p2-preview',head_sha:env.EXPECTED_PREVIEW_HEAD,status:'completed',conclusion:'success',external_id:marker.buildId,details_url:'https://dash.cloudflare.com/8146f4242cfc2ac9c1f89aa44e7b823d/workers/services/view/simplelife-inbox-p2-preview/production/previews/'+marker.branch+'/builds/'+marker.buildId};
const url=branchPreviewUrl(marker.branch);
const json=(data,cache='no-store')=>new Response(JSON.stringify(data),{headers:{'cache-control':cache}});
test('Preview alias is restricted and marker binds exact source',()=>{
 assert.equal(url,'https://phase8-shared-spaces-20261210-simplelife-inbox-p2-preview.robvg9.workers.dev');
 for(const invalid of ['../main','feature/foo','main.example.com','a'.repeat(80),'UPPER']) assert.equal(branchPreviewUrl(invalid),null);
 assert.equal(validateProvenance(marker,env),marker);
 assert.throws(()=>validateProvenance({...marker,sourceSha:'b'.repeat(40)},env));
 assert.throws(()=>validateProvenance({...marker,branch:'other'},env));
 assert.throws(()=>validateProvenance({...marker,buildId:'bad'},env));
});
test('only an official successful matching build check attests the alias',()=>{
 assert.equal(providerCheckMatches(check,marker,env),true);
 for(const changed of [{app:{slug:'other'}},{head_sha:'b'.repeat(40)},{external_id:'different'},{conclusion:'failure'},{details_url:'https://evil.example/build'}]) assert.equal(providerCheckMatches({...check,...changed},marker,env),false);
});
test('direct preview resolution fails closed on stale marker, check or cache',async()=>{
 const fetcher=async input=>String(input).startsWith('https://api.github.com/')?json({check_runs:[check]}):json(marker);
 assert.deepEqual(await findAttestedBranchPreview(env,fetcher),{url,commitHash:marker.sourceSha,buildId:marker.buildId});
 await assert.rejects(()=>findAttestedBranchPreview(env,async input=>String(input).startsWith('https://api.github.com/')?json({check_runs:[]}):json(marker)));
 await assert.rejects(()=>readPreviewProvenance(url,env,async()=>json({...marker,sourceSha:'b'.repeat(40)})));
 await assert.rejects(()=>readPreviewProvenance(url,env,async()=>json(marker,'public, max-age=600')));
 await assert.rejects(()=>readPreviewProvenance('https://evil.example/',env,async()=>json(marker)));
});
