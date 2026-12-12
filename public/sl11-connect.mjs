import {parsePopup,channelName,pack,matchesMessage,receive,popupUrl,sourceOrigins,labels} from './sl11-window.mjs';
const by=id=>document.getElementById(id),status=by('status'),open=by('open'),cancel=by('cancel');
const req=parsePopup(location.hash,new URLSearchParams(location.hash.slice(1)).get('source'));
if(!req||req.destination!==location.origin||typeof BroadcastChannel!=='function'){
 status.textContent='Inicia esta conexión desde SimpleLife. No se ha autorizado ninguna lectura.';
 cancel.textContent='Cerrar';cancel.addEventListener('click',()=>window.close());
}else{
 const channel=new BroadcastChannel(channelName(req)),sourceOrigin=sourceOrigins[req.source],name=req.source==='cuevacoin'?'CuevaCoin':'BattleCruiser';
 let peer=null,stage='waiting',terminal=false;
 by('detail').textContent=labels[req.metric]+' · '+req.unit;open.textContent='Continuar a '+name;
 const send=(type,payload=null)=>channel.postMessage(pack(req,type,payload));
 function forward(data){if(peer)peer.postMessage(data,sourceOrigin)}
 function end(message,closeSource=false){terminal=true;stage='terminal';clearTimeout(timer);open.disabled=true;status.textContent=message;cancel.textContent='Cerrar';if(closeSource)try{peer?.close()}catch{}channel.close();}
 const timer=setTimeout(()=>{if(!terminal){send('cancel');end('La conexión caducó. Vuelve a SimpleLife.',true)}},10*60*1000);
 channel.addEventListener('message',e=>{
  if(terminal)return;const d=e.data;
  if(stage==='waiting'&&matchesMessage(d,req,'ack')){stage='ready';open.disabled=false;status.textContent='Pulsa Continuar y autoriza la lectura en '+name+'.';return}
  if(matchesMessage(d,req,'cancel')){end('Conexión cancelada.',true);return}
  if(matchesMessage(d,req,'error')){forward(d);end('La lectura no fue confirmada. Vuelve a SimpleLife.');return}
  if(stage==='challenge'&&matchesMessage(d,req,'challenge')){stage='receipt';forward(d);return}
  if(stage==='complete'&&matchesMessage(d,req,'complete')){forward(d);end('¡Lectura verificada! Ya puedes volver a SimpleLife.');}
 });
 window.addEventListener('message',e=>{
  if(terminal||!peer)return;
  for(const type of ['error','cancel'])if(receive(e,peer,sourceOrigin,req,type)){send(type);end('La lectura no fue confirmada.',type==='cancel');return}
  if(stage==='selection'&&receive(e,peer,sourceOrigin,req,'selection')){stage='challenge';send('selection',e.data.payload);status.textContent='Comprobando la lectura autorizada…';return}
  if(stage==='receipt'&&receive(e,peer,sourceOrigin,req,'receipt')){stage='complete';send('receipt',e.data.payload);}
 });
 open.addEventListener('click',()=>{if(stage!=='ready'||terminal)return;try{peer=window.open(popupUrl(req),'_blank','popup,width=560,height=740')}catch{}if(!peer){status.textContent='Permite ventanas emergentes y vuelve a pulsar Continuar.';return}stage='selection';open.disabled=true;status.textContent='Selecciona el recurso y pulsa Autorizar lectura en '+name+'.';});
 cancel.addEventListener('click',()=>{if(!terminal){send('cancel');end('Conexión cancelada.',true)}window.close()});
 // Retry only the handshake. Never replay selections, approvals or receipts.
 let attempts=0;
 function announce(){
  if(terminal||stage!=='waiting')return;
  if(++attempts>12){end('SimpleLife no respondió. Cierra esta pestaña y vuelve a iniciar la conexión.');return;}
  send('ready');setTimeout(announce,1000);
 }
 announce();
}
