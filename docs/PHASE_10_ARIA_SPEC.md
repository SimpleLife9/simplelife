# SL-10 — ARIA transversal

Base certificada: `b323a13d5d02aa24017d062a9dbdf7762a77936d`.
Contrato: visión maestra §10 y Anexo 142.

## Primer incremento

Desde Más → ARIA, el usuario puede consultar tareas y objetivos propios de forma explícita. Cada consulta limita campos, filas y propietario. Cambiar u ocultar la consulta invalida las respuestas anteriores. Se mantiene la ruta local de Inbox.

## Herramienta de revisión de bloqueos

El acceso «Consultar ARIA» está disponible desde el encabezado. El titular puede autorizar y revocar la revisión de sus tareas bloqueadas. La función valida la identidad y el permiso en cada consulta, también en los reintentos. Cada recibo conserva la fecha, el identificador y la cantidad. El historial privado muestra las diez últimas revisiones. La comparación de días se calcula a petición del titular con las observaciones que están a la vista.

La revisión diaria requiere un segundo consentimiento. La aplicación solicita la comprobación al abrirse, recuperar conectividad o volver al primer plano. PostgreSQL serializa el permiso, la revocación y la revisión por perfil. Una restricción única limita los recibos automáticos a uno por día UTC y titular, incluso entre dispositivos. Revocar el permiso principal desactiva también la revisión diaria. Estas consultas utilizan SQL en SimpleLife y no llaman a un proveedor de modelos.

## Gates pendientes

Una revisión manual con bloqueos permite proponer un recordatorio privado. El usuario elige la hora local y confirma la creación en Tiempo y concentración. La aprobación verifica nuevamente identidad, permiso y recibo, e inserta el recordatorio y su fecha de aprobación en una transacción. Repetir la misma aprobación devuelve el resultado previo. La revisión diaria carece de autorización para crear recordatorios.

- Asistente contextual y propuestas con confirmación. Verificar el contrato y la autorización real del runtime existente antes de conectarlo.
- Extender los permisos a las herramientas canónicas restantes, propuestas de copiloto y confirmaciones de acciones sensibles.
- Aprendizaje confirmado, ejecución en segundo plano con autorización explícita, costes y auditoría con datos mínimos.
- Pruebas de aislamiento, revocación, reintentos y acciones sensibles. CI del candidato exacto, Preview y DEV.

La integración con el runtime de ARIA, el procesamiento externo y las mutaciones de agente siguen pendientes. Antes de conectar datos privados se requiere una ruta admitida por el runtime para SimpleLife DEV, emisión de contexto de misión y verificación de modelo, región, retención y cuota según la decisión del proyecto. La función de ejecución en la rama principal de aria-worker conserva la pausa global. El estado desplegado y los permisos específicos de SimpleLife requieren evidencia independiente.
