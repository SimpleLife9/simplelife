import {useEffect,useRef,useState} from 'react';
import {LOCAL_STT_MAX_AUDIO_BYTES,LOCAL_STT_MAX_DURATION_SECONDS} from '../../inbox/domain/local-voice-transcription.js';
const mimes=['audio/webm;codecs=opus','audio/webm','audio/ogg;codecs=opus','audio/mp4'];
export function PlannerVoiceInput({onFile,disabled}){
 const [recording,setRecording]=useState(false),[requesting,setRequesting]=useState(false),[error,setError]=useState('');
 const recorder=useRef(null),stream=useRef(null),alive=useRef(true),timer=useRef(null),generation=useRef(0);
 const supported=Boolean(globalThis.navigator?.mediaDevices?.getUserMedia&&globalThis.MediaRecorder);
 const release=()=>{clearTimeout(timer.current);stream.current?.getTracks().forEach(t=>t.stop());stream.current=null;recorder.current=null;};
 useEffect(()=>{alive.current=true;return()=>{alive.current=false;generation.current++;const r=recorder.current;if(r){r.onstop=null;r.ondataavailable=null;r.onerror=null;if(r.state!=='inactive')try{r.stop();}catch{}}release();};},[]);
 const stop=()=>{const r=recorder.current;if(r&&r.state!=='inactive')r.stop();};
 const start=async()=>{
   if(!supported||disabled||recording||requesting)return;
   const token=++generation.current;setRequesting(true);setError('');
   try{
     const source=await navigator.mediaDevices.getUserMedia({audio:true});
     if(!alive.current||generation.current!==token){source.getTracks().forEach(t=>t.stop());return;}
     stream.current=source;
     const mime=mimes.find(x=>MediaRecorder.isTypeSupported(x));
     const r=mime?new MediaRecorder(source,{mimeType:mime}):new MediaRecorder(source);recorder.current=r;
     let chunks=[],bytes=0,failed=false;
     r.ondataavailable=e=>{if(!e.data?.size||failed)return;bytes+=e.data.size;if(bytes>LOCAL_STT_MAX_AUDIO_BYTES){failed=true;chunks=[];setError('La grabación supera 25 MiB.');stop();return;}chunks.push(e.data);};
     r.onerror=()=>{failed=true;chunks=[];setError('La grabación se interrumpió.');stop();};
     r.onstop=()=>{const type=(r.mimeType||chunks[0]?.type||'audio/webm').split(';')[0];const ext=type.includes('ogg')?'ogg':type.includes('mp4')?'m4a':'webm';const blob=new Blob(chunks,{type});chunks=[];release();if(!alive.current||generation.current!==token)return;setRecording(false);if(!failed&&blob.size)void onFile(new File([blob],'cambio-del-dia.'+ext,{type}));else if(!failed)setError('La grabación quedó vacía.');};
     r.start(250);timer.current=setTimeout(stop,(LOCAL_STT_MAX_DURATION_SECONDS-1)*1000);setRecording(true);
   }catch(e){release();if(alive.current)setError(e?.name==='NotAllowedError'?'Permiso de micrófono denegado. Puedes escribir o seleccionar un audio.':'No se pudo iniciar la grabación.');}
   finally{if(alive.current)setRequesting(false);}
 };
 return <div><button type="button" className="button" disabled={!supported||disabled||requesting} onClick={recording?stop:start}>{requesting?'Solicitando micrófono…':recording?'Detener y transcribir localmente':'Grabar cambio del día'}</button>{recording&&<p role="status">Grabando únicamente en el dispositivo · máximo 2 minutos.</p>}{!supported&&<small>Micrófono no disponible; puedes seleccionar un archivo de audio.</small>}{error&&<p role="alert">{error}</p>}</div>;
}
