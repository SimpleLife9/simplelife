import test from 'node:test';
import assert from 'node:assert/strict';
import {interpretDayChange,suggestCapacityPattern} from './planner-context.js';
test('only explicit bounded availability and rest are interpreted',()=>{
 assert.equal(interpretDayChange('Me quedan 2 horas').minutes,120);
 assert.equal(interpretDayChange('Tengo 45 minutos').minutes,45);
 assert.equal(interpretDayChange('Necesito descansar').kind,'rest');
 assert.equal(interpretDayChange('No tengo tiempo').minutes,0);
 for(const text of ['Tengo menos 2 horas','No tengo 3 horas','Tengo 25 horas','Tengo 1 hora y 30 minutos','Tengo poca energía',''])assert.equal(interpretDayChange(text).kind,'clarify',text);
 assert.equal(interpretDayChange('Necesito mover la reunión').kind,'authorization');
});
test('learning is a suggestion from multiple accepted days, never from a single session',()=>{
 const rows=Array.from({length:5},(_,i)=>({plan_date:'2026-12-0'+(i+1),revision:1,decision:'accepted',capacity_minutes:60+i}));
 assert.equal(suggestCapacityPattern(rows.slice(0,4)),null);
 assert.deepEqual(suggestCapacityPattern(rows).minutes,62);
 assert.equal(suggestCapacityPattern([...rows,{...rows[0],revision:2,decision:'closed'}]).minutes,62);
 assert.equal(suggestCapacityPattern([...rows,{...rows[0],revision:2,decision:'rejected'}]),null);
});
