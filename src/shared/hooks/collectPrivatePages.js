// Each page is ordered by a unique key. Never silently truncate or count repeated rows.
export async function collectPrivatePages(fetchPage,key,{pageSize=500,maxRows=20000}={}){
 const seen=new Set(),rows=[];
 for(let offset=0;offset<=maxRows;offset+=pageSize){
   const {data,error}=await fetchPage(offset,offset+pageSize-1);
   if(error)throw error;
   if(!Array.isArray(data)||data.length>pageSize)throw new Error('Respuesta de historial no válida.');
   for(const row of data){
     const id=key(row);
     if(seen.has(id))throw new Error('El historial cambió durante la lectura. Actualiza la pantalla.');
     seen.add(id);rows.push(row);
     if(rows.length>maxRows)throw new Error('Historial demasiado amplio para esta vista.');
   }
   if(data.length<pageSize)return rows;
 }
 throw new Error('Historial demasiado amplio para esta vista.');
}
