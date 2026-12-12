import test from 'node:test';
import assert from 'node:assert/strict';
import {createConsentController} from '../dev/sl11/source-consent-ui.mjs';
const now=Date.parse('2026-12-11T22:01:00.000Z');
const c={source:'cuevacoin',metric:'payable_contact_total',scope:{contactId:'cccccccc-cccc-4ccc-8ccc-cccccccccccc'},unit:'CUP',period:{from:'2026-12-11',to:'2026-12-11'},expiresAt:'2026-12-11T22:05:00.000Z',nonce:'a'.repeat(64)};
const envelope={challenge:c,signature:'b'.repeat(128)};
const raw=JSON.stringify(envelope);
function setup(){const calls=[];let t=now;const invoke=async b=>{calls.push(b);return b.action==='inspect'?{verified:true,...c}:{receipt:{source:c.source,nonce:c.nonce},signature:'c'.repeat(128)}};return {calls,invoke,clock:()=>t,expire:()=>{t=Date.parse(c.expiresAt)}}}
test('preview is verified before explicit approval and receipt cannot be repeated',async()=>{const s=setup(),ui=createConsentController({source:'cuevacoin',...s});await assert.rejects(ui.approve(true));const p=await ui.inspect(raw);assert.equal(p.label,'Deuda pendiente por contacto');assert.equal(s.calls.length,1);await assert.rejects(ui.approve(false));assert.equal(s.calls.length,1);assert.ok((await ui.approve(true)).includes('receipt'));assert.equal(s.calls.length,2);await assert.rejects(ui.approve(true))});
test('rejects wrong source, tampered preview and expired or reset approval',async()=>{const s=setup(),ui=createConsentController({source:'cuevacoin',...s});await assert.rejects(ui.inspect(JSON.stringify({...envelope,challenge:{...c,source:'battlecruiser'}})));assert.equal(s.calls.length,0);const bad=createConsentController({source:'cuevacoin',clock:s.clock,invoke:async()=>({verified:true,...c,unit:'USD'})});await assert.rejects(bad.inspect(raw));await ui.inspect(raw);ui.reset();await assert.rejects(ui.approve(true));await ui.inspect(raw);s.expire();await assert.rejects(ui.approve(true))});
