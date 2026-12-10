import test from 'node:test';
import assert from 'node:assert/strict';
import {answerContext} from './localContextAssistant.js';
test('local assistant counts and lists only explicitly chosen context',()=>{
 assert.deepEqual(answerContext('¿Cuántas tareas tengo?','Tareas pendientes',['A','B']),{summary:'Tareas pendientes: 2 registros visibles.',titles:[]});
 assert.deepEqual(answerContext('¿Qué tareas tengo?','Tareas pendientes',['A','B']).titles,['A','B']);
 assert.match(answerContext('¿Cuántas tareas?','Tareas pendientes',Array(20).fill('A')).summary,/puede haber más/);
});
test('local assistant refuses unsupported attributes, other contexts and actions',()=>{
 for(const q of ['¿Cuántos proyectos?','¿Qué tareas vencen hoy?','Crea una tarea','¿Qué tarea debo priorizar?','¿Qué tareas compartidas?','Dime el costo','¿Qué tareas son importantes?','¿Qué tareas debo hacer?'])assert.equal(answerContext(q,'Tareas pendientes',['A']),null);
 assert.equal(answerContext('¿Cuántas tareas?','Tareas pendientes',Array(21).fill('A')),null);
});
