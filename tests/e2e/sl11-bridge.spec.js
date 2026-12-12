import {test,expect} from '@playwright/test';
import {readFileSync} from 'node:fs';
import worker from '../../src/worker.js';
import {bridgeUrl,channelName,pack} from '../../src/features/integrations/domain/sl11-window.mjs';
const req={flow:'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',destination:'https://fixture-simplelife-inbox-p2-preview.robvg9.workers.dev',source:'battlecruiser',metric:'inventory_value',unit:'CUP'};
const selection={scope:{warehouseId:'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'},from:'2026-12-12',to:'2026-12-12'};
for(const dropReady of [false,true])test('isolated app authorizes via a non-isolated same-origin bridge without clipboard'+(dropReady?' after a lost handshake':''),async({page,context})=>{
 const main=`<!doctype html><button id="open">Conectar</button><p id="state"></p><script>
 const req=${JSON.stringify(req)},c=new BroadcastChannel(${JSON.stringify(channelName(req))});
 let ignoreFirst=${dropReady};
 const send=(type,payload=null)=>c.postMessage({protocol:'sl11-window-v1',flow:req.flow,type,payload});
 c.onmessage=e=>{if(e.data.flow!==req.flow)return;if(e.data.type==='ready'){if(ignoreFirst){ignoreFirst=false;return;}send('ack');}if(e.data.type==='selection'){document.querySelector('#state').textContent='selection received';send('challenge',{fixture:true});}if(e.data.type==='receipt'){document.querySelector('#state').textContent='receipt received';send('complete');}};
 document.querySelector('#open').onclick=()=>window.open(${JSON.stringify(bridgeUrl(req))},'_blank','popup');
 </script>`;
 const source=`<!doctype html><button id="authorize">Autorizar lectura</button><p id="state"></p><script>
 const req=${JSON.stringify(req)},selection=${JSON.stringify(selection)};
 const send=(type,payload=null)=>window.opener.postMessage({protocol:'sl11-window-v1',flow:req.flow,type,payload},req.destination);
 document.querySelector('#state').textContent=window.opener?'opener present':'no opener';
 document.querySelector('#authorize').onclick=()=>send('selection',selection);
 window.onmessage=e=>{if(e.source!==window.opener||e.origin!==req.destination||e.data.flow!==req.flow)return;if(e.data.type==='challenge')send('receipt',{fixture:true});if(e.data.type==='complete')document.querySelector('#state').textContent='completed'};
 </script>`;
 await context.route(req.destination+'/**',async route=>{
  const pathname=new URL(route.request().url()).pathname;
  const asset=pathname==='/'?main:readFileSync(new URL('../../public'+pathname,import.meta.url),'utf8');
  const type=pathname.endsWith('.mjs')?'text/javascript':pathname.endsWith('.css')?'text/css':'text/html';
  const res=await worker.fetch(new Request(route.request().url(),{headers:{'sec-fetch-mode':route.request().isNavigationRequest()?'navigate':'cors'}}),{ASSETS:{fetch:async()=>new Response(asset,{headers:{'content-type':type}})}});
  await route.fulfill({status:res.status,headers:Object.fromEntries(res.headers),body:await res.text()});
 });
 await context.route('https://battlecruiser.robvg9.workers.dev/**',r=>r.fulfill({contentType:'text/html',body:source}));
 await page.goto(req.destination+'/');expect(await page.evaluate(()=>crossOriginIsolated)).toBe(true);
 const bridgePromise=context.waitForEvent('page');await page.getByRole('button',{name:'Conectar'}).click();const bridge=await bridgePromise;
 await expect(bridge.getByRole('button',{name:'Continuar a BattleCruiser'})).toBeEnabled();expect(await bridge.evaluate(()=>crossOriginIsolated)).toBe(false);
 const sourcePromise=context.waitForEvent('page');await bridge.getByRole('button',{name:'Continuar a BattleCruiser'}).click();const src=await sourcePromise;
 await expect(src.locator('#state')).toHaveText('opener present');await src.getByRole('button',{name:'Autorizar lectura'}).click();
 await expect(page.locator('#state')).toHaveText('receipt received');await expect(src.locator('#state')).toHaveText('completed');await expect(bridge.getByRole('status')).toContainText('Lectura verificada');
 expect(await page.evaluate(()=>crossOriginIsolated)).toBe(true);
});
