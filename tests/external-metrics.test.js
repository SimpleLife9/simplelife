import test from 'node:test';
import assert from 'node:assert/strict';
import {closedSales,inventoryValue,payableByContact,compareConnectedMetric,assessStoredMetricReceipt} from '../src/features/integrations/domain/externalMetrics.js';
const warehouseId='aaaaaaaa-aaaa-4aaa-aaaa-aaaaaaaaaaaa',contactId='bbbbbbbb-bbbb-4bbb-bbbb-bbbbbbbbbbbb',p='cccccccc-cccc-4ccc-cccc-cccccccccccc',v='dddddddd-dddd-4ddd-dddd-dddddddddddd',other='eeeeeeee-eeee-4eee-eeee-eeeeeeeeeeee';
const observedAt='2026-12-11T22:00:00Z';
const salesArgs={warehouseId,from:'2026-12-10',to:'2026-12-11',observedAt,sourceCurrency:'CUP'};
const sales={jornadas_cerradas:2,jornadas_con_datos:2,jornadas_sin_datos:0,ingresos:30.25,jornadas:[{id:p,fecha:'2026-12-10',total:10.25},{id:v,fecha:'2026-12-11',total:20}]};
test('closed jornada report is exact minor-unit sum and labelled estimated',()=>{
 const x=closedSales(sales,salesArgs);assert.equal(x.valueMinor,'3025');assert.equal(x.quality,'source_reported_estimate');
 assert.equal(closedSales(sales,{...salesArgs,jornadaId:p}).valueMinor,'1025');
 assert.equal(compareConnectedMetric(x,{},{sourceReceiptVerified:true}),'unproven');
});
test('closed sales fail closed on missing, duplicate, inconsistent or out-of-period reports',()=>{
 for(const report of [{...sales,jornadas_sin_datos:1},{...sales,ingresos:30.24},{...sales,jornadas:[sales.jornadas[0],sales.jornadas[0]]},{...sales,jornadas:[sales.jornadas[0],{...sales.jornadas[1],fecha:'2026-12-12'}]},{...sales,jornadas_cerradas:0,jornadas_con_datos:0,jornadas:[],ingresos:null}])assert.throws(()=>closedSales(report,salesArgs));
 assert.throws(()=>closedSales(sales,{...salesArgs,from:'2026-02-30'}));
 assert.throws(()=>closedSales(sales,{...salesArgs,sourceCurrency:undefined}));
});
const inventoryArgs={warehouseId,observedAt,sourceCurrency:'CUP',complete:true};
const ordinary=[{producto_id:p,cantidad:2,costo_promedio:5,valor_inventario:10},{producto_id:v,cantidad:2,costo_promedio:5,valor_inventario:10},{producto_id:other,cantidad:1,costo_promedio:3,valor_inventario:3}];
const mixed=[{producto_id:p,cantidad:2,costo_promedio:5,valor_inventario:10,variantes:[{producto_id:v}]}];
test('inventory counts mixed parents once, not their ordinary variants',()=>assert.equal(inventoryValue(ordinary,mixed,inventoryArgs).valueMinor,'1300'));
test('inventory incomplete source and missing cost are not zero',()=>{
 assert.throws(()=>inventoryValue(ordinary,mixed,{...inventoryArgs,complete:false}));
 assert.throws(()=>inventoryValue([],[],inventoryArgs));
 assert.throws(()=>inventoryValue([{...ordinary[2],costo_promedio:null}],[],inventoryArgs));
 assert.throws(()=>inventoryValue(ordinary,[...mixed,...mixed],inventoryArgs));
});
const debtArgs={contactId,unit:'CUP',observedAt,contactAuthorized:true};
const debt=[{obligation_id:p,contact_id:contactId,currency:'CUP',direction:'payable',remaining_minor:'100000000'},{obligation_id:v,contact_id:contactId,currency:'CUP',direction:'payable',remaining_minor:'500'}];
test('debt uses exact minor units and explicit verified contact scope',()=>{
 assert.equal(payableByContact(debt,debtArgs).valueMinor,'100000500');
 const zero=payableByContact([],debtArgs);assert.equal(zero.valueMinor,'0');assert.equal(zero.metric,'payable_contact_total');
 assert.throws(()=>payableByContact([],{...debtArgs,contactAuthorized:false}));
});
test('debt refuses cross-contact, currency, direction, duplicate and malformed amounts',()=>{
 for(const row of [{...debt[0],contact_id:other},{...debt[0],currency:'USD'},{...debt[0],direction:'receivable'},{...debt[0],remaining_minor:'-1'},{...debt[0],remaining_minor:1}])assert.throws(()=>payableByContact([row],debtArgs));
 assert.throws(()=>payableByContact([debt[0],debt[0]],debtArgs));
});
test('goal comparison is fail closed on unverified, stale, future, wrong source, scope, unit or period',()=>{
 const x=payableByContact([],debtArgs),c={...x,targetMinor:'0',comparison:'lte'},policy={now:'2026-12-11T22:01:00Z',maxAgeMs:60000,sourceReceiptVerified:true};
 assert.equal(compareConnectedMetric(x,c,policy),'satisfied');
 for(const bad of [{...policy,sourceReceiptVerified:false},{...policy,now:'2026-12-11T22:02:00Z'},{...policy,now:'2026-12-11T21:59:00Z'}])assert.equal(compareConnectedMetric(x,c,bad),'unproven');
 for(const bad of [{...c,unit:'USD'},{...c,source:'battlecruiser'},{...c,scope:{contactId:other}},{...c,period:{from:'2026-12-10',to:'2026-12-11'}}])assert.equal(compareConnectedMetric(x,bad,policy),'unproven');
});

test('canonical mixed inventory permits one explicitly undistributed parent opening without adding it twice',()=>{
 const family={...mixed[0],variantes:[...mixed[0].variantes,{producto_id:null,nombre:'Inventario inicial sin distribuir',valor_inventario:4}]};
 assert.equal(inventoryValue(ordinary,[family],inventoryArgs).valueMinor,'1300');
 assert.throws(()=>inventoryValue(ordinary,[{...family,variantes:[...family.variantes,family.variantes.at(-1)]}],inventoryArgs));
 assert.throws(()=>inventoryValue(ordinary,[{...family,variantes:[{producto_id:null,nombre:'Unknown'}]}],inventoryArgs));
});

test('owner-scoped stored receipt compares exact target and never promotes estimates, stale or revoked evidence',()=>{
 const ownerId=p,from='2026-12-11',to=from,now='2026-12-11T22:01:00Z';
 const link={id:v,owner_user_id:ownerId,success_criterion_id:other,source:'cuevacoin',metric:'payable_contact_total',source_scope:{contactId},unit:'CUP',status:'active'};
 const criterion={id:other,owner_user_id:ownerId,status:'active',unit:'CUP',comparison:'lte',target_value:'0.00',valid_until:null};
 const receipt={id:warehouseId,owner_user_id:ownerId,link_id:v,unit:'CUP',period_start:from,period_end:to,observed_at:'2026-12-11T22:00:00.123456+00:00',received_at:'2026-12-11T22:00:01.654321+00:00',value_minor:'0',quality:'source_reported'};
 const cfg={ownerId,from,to,now,sourceReceiptVerified:true};
 assert.equal(assessStoredMetricReceipt(receipt,link,criterion,cfg),'threshold_met');
 assert.equal(assessStoredMetricReceipt({...receipt,value_minor:'1'},link,criterion,cfg),'threshold_not_met');
 assert.equal(assessStoredMetricReceipt({...receipt,quality:'source_reported_estimate'},link,criterion,cfg),'estimate');
 assert.equal(assessStoredMetricReceipt(receipt,{...link,status:'revoked'},criterion,cfg),'unavailable');
 assert.equal(assessStoredMetricReceipt(receipt,link,criterion,{...cfg,sourceReceiptVerified:false}),'unavailable');
 assert.equal(assessStoredMetricReceipt({...receipt,owner_user_id:contactId},link,criterion,cfg),'unavailable');
 assert.equal(assessStoredMetricReceipt(receipt,link,criterion,{...cfg,from:'2026-12-10'}),'different_period');
 assert.equal(assessStoredMetricReceipt(receipt,link,criterion,{...cfg,now:'2026-12-13T22:00:00Z'}),'historical');
 assert.equal(assessStoredMetricReceipt(receipt,link,{...criterion,target_value:'0.001'},cfg),'unavailable');
});

test('FORTUNA keeps authorized zero, absent rows, currency mismatch and failed reads distinct',()=>{
 for(const unit of ['CUP','USD','EUR']){
  const args={...debtArgs,unit};
  const result=payableByContact(debt.map(row=>({...row,currency:unit})),args);
  assert.equal(result.unit,unit);
  assert.equal(result.valueMinor,'100000500');
  assert.equal(payableByContact([],args).valueMinor,'0');
  for(const unavailable of [undefined,null,{error:true}])assert.throws(()=>payableByContact(unavailable,args));
  assert.throws(()=>payableByContact([{...debt[0],currency:unit==='EUR'?'USD':'EUR'}],args));
 }
});
