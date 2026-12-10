import {useState} from 'react';
import {answerContext} from './localContextAssistant.js';
export function LocalContextAssistant({label,titles}) {
 const [question,setQuestion]=useState(''),[history,setHistory]=useState([]);
 function ask(event) {
  event.preventDefault();
  const text=question.trim();if(!text)return;
  const answer=answerContext(text,label,titles);
  setHistory(old=>[...old.slice(-4),{question:text,answer}]);setQuestion('');
 }
 return <section aria-label="Asistente contextual local">
  <h3>Asistente contextual local</h3>
  <p>Pregunta por el total o la lista de registros visibles de este contexto. Las respuestas se calculan en el navegador; no se envían preguntas ni datos a un modelo y no se ejecutan cambios.</p>
  <form className="space-form" onSubmit={ask}>
   <label>Pregunta sobre este contexto<input value={question} maxLength={200} onChange={event=>setQuestion(event.target.value)} placeholder="¿Cuántos registros tengo?"/></label>
   <button type="submit" disabled={!question.trim()} className="button button-secondary">Preguntar</button>
  </form>
  {history.length>0&&<button type="button" className="button button-secondary" onClick={()=>setHistory([])}>Borrar conversación local</button>}
  <div aria-live="polite">{history.map((entry,i)=><div key={i}><p><strong>Tú:</strong> {entry.question}</p>
   <p><strong>ARIA local:</strong> {entry.answer?.summary??'No puedo responder eso con este contexto. Puedo contar o listar los registros visibles; no infiero prioridades ni realizo acciones.'}</p>
   {!!entry.answer?.titles.length&&<ul>{entry.answer.titles.map((title,j)=><li key={j}>{title}</li>)}</ul>}
  </div>)}</div>
 </section>;
}
