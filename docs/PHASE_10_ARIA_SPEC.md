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

## Transporte aislado de contexto DEV

ARIA_DEV (us-east-1, gratuito) tiene el runtime canónico aria-execution-runtime-v1 desplegado desde la fuente b7bdae5bc0dff76155ca948d44af69f3b561db9d, con la pausa intacta y sin copiar datos ni credenciales. El adaptador dev/aria/simplelife-context-v1 recibe una capacidad aleatoria de 256 bits, de un uso, 90 segundos, emitida por SimpleLife para el contexto elegido explícitamente. No recibe el JWT de sesión ni identificadores o texto personal. El origen calcula un total acotado a 100 y conserva la autoridad. El usuario puede revocar permisos pendientes; las operaciones se serializan por propietario. Límite 20 emisiones/10 minutos. La tabla privada conserva hash y metadatos mínimos; se limpian hasta 100 filas caducadas hace más de una hora al emitir, sin cron. La retención final sigue abierta. El interruptor se instala apagado; habilitar solo en DEV tras certificación. UI limitada al Preview de SL-10 y loopback local; el adaptador comprueba su proyecto de ejecución y no pertenece a la ruta de despliegue de SimpleLife. No ejecuta modelos, misiones ni herramientas: la integración de inferencia canónica y los restantes modos de ARIA requieren sus propias pruebas.

## Revisión real de servidor y aprendizaje confirmado

El agente local solo cuenta bloqueos privados con un nuevo consentimiento independiente (no se reutiliza el permiso de revisión al abrir la app). Una ejecución en el servidor procesa hasta 50 perfiles activos por lote, bloquea permiso y perfil, respeta revocación y comparte la unicidad por día UTC con revisión en primer plano. Solo el rol administrador de la base puede invocar el lote; no está expuesto al cliente. Instalar el job pg_cron exclusivamente en SimpleLife DEV tras CI exacta; frecuencia horaria, sin llamadas externas ni costes contratados. Las propuestas de recordatorio siguen necesitando confirmación manual; la revisión automática no puede crearlas. El usuario puede confirmar si desea futuras sugerencias de recordatorio; el recibo conserva la elección y fecha, reintentos iguales son idempotentes, una elección distinta en el mismo recibo se rechaza. Revocar bloquea nuevas revisiones y feedback. El asistente contextual local admite preguntas limitadas a contar/listar los registros visibles, no usa modelo generativo, no infiere prioridades, no escribe ni envía preguntas; al cambiar el contexto desaparece su conversación local. Estos son incrementos funcionales, no certificación de inferencia canónica ni del puente positivo alojado.
