import test from 'node:test';import assert from 'node:assert/strict';import {buildProgressGraph} from './progress-graph.js';
const node=(id,satisfied=false,extra={})=>({id,satisfied,status:satisfied?'completed':'active',...extra});
const edge=(d,p,status='confirmed')=>({id:d+p,dependent_node_id:d,prerequisite_node_id:p,status});
test('suggestions are advisory, confirmed pending requirements are blocking, actual completion unlocks',()=>{
 let graph=buildProgressGraph([node('a'),node('b')],[edge('a','b','suggested')]);assert.equal(graph.state('a').status,'recommended');
 graph=buildProgressGraph([node('a'),node('b')],[edge('a','b')]);assert.equal(graph.state('a').status,'blocked');
 graph=buildProgressGraph([node('a'),node('b',true)],[edge('a','b')]);assert.equal(graph.state('a').status,'ready');
});
test('missing, cancelled and archived evidence require review, not invented completion',()=>{
 for(const nodes of [[node('a')],[node('a'),node('b',true,{unavailable:true})],[node('a'),node('b',false,{status:'cancelled'})]])assert.equal(buildProgressGraph(nodes,[edge('a','b')]).state('a').status,'review');
});
test('route is prerequisite-first, shared identity appears once, suggested branches do not enter confirmed routes',()=>{
 const graph=buildProgressGraph(['a','b','c','d','e'].map(x=>node(x)),[edge('a','b'),edge('a','c'),edge('b','d'),edge('c','d'),edge('a','e','suggested')]);
 assert.deepEqual(graph.route('a').steps.map(x=>x.id),['d','b','c','a']);assert.equal(graph.wouldCycle('d','a'),true);assert.equal(graph.wouldCycle('e','d'),false);
});
test('corrupt cyclic graph and bounded traversal fail closed',()=>{const graph=buildProgressGraph([node('a'),node('b')],[edge('a','b'),edge('b','a')]);assert.equal(graph.route('a').incomplete,true);assert.equal(graph.route('a',1).incomplete,true);});

test('alternatives are OR within group, AND between groups; suggested alternatives never satisfy',()=>{
 const nodes=[node('a'),node('b',true),node('c')],edges=[{...edge('a','b'),alternative_group:'Ruta'},{...edge('a','c'),alternative_group:'Ruta'}];
 const c={id:'money',dependent_node_id:'a',prerequisite_node_id:null,status:'confirmed',condition_state:'pending'};
 assert.equal(buildProgressGraph(nodes,edges).state('a').status,'ready');
 assert.equal(buildProgressGraph(nodes,edges,[c]).state('a').status,'blocked');
 assert.equal(buildProgressGraph(nodes,edges,[{...c,alternative_group:'Ruta'}]).state('a').status,'ready');
 assert.equal(buildProgressGraph(nodes,[{...edges[0],status:'suggested'},edges[1]],[{...c,status:'suggested',condition_state:'suggested'}]).state('a').status,'blocked');
 assert.equal(buildProgressGraph(nodes,edges,[{...c,condition_state:'review'}]).state('a').status,'review');
});

test('manual and entity requirements with equal UUIDs are independently mandatory',()=>{
 const nodes=[node('a'),node('b',true)],e=edge('a','b');
 const manual={id:e.id,dependent_node_id:'a',prerequisite_node_id:null,status:'confirmed',condition_state:'pending'};
 assert.equal(buildProgressGraph(nodes,[e],[manual]).state('a').status,'blocked');
});
