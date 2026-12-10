# SL-09 — Tiempo y concentración
Estado: EN DESARROLLO. Base certificada SL-08 ed307c4.

## Primer incremento
Módulo Más > Tiempo y concentración. Temporizador, cronómetro, Deep Work y descanso con pausa/reanudación, cálculo por marcas horarias, recuperación local, finalización idempotente, historial local por perfil y preparación explícita del siguiente descanso/enfoque. La pausa no contabiliza tiempo ausente. No hay escritura en Agenda ni en espacios compartidos. El registro local no es sincronización ni garantía de entrega; multi-pestaña, reloj del dispositivo y eliminación de almacenamiento siguen siendo límites.

## Pendientes de fase
- Persistencia privada en DEV, RLS y pruebas multiidentidad; sesiones, revisión y ciclos configurables, vínculos explícitos con tareas.
- Alarmas/recordatorios, recurrencia con zona IANA, preferencias y ocurrencias/recibos idempotentes; avisos privados, consentimiento, cancelación y reprogramación.
- Pruebas de navegador, recuperación real, límites por plataforma, certificación Preview/CI exacta, DEV, merge y post-merge.
- No prometer alarmas críticas ni ejecución en segundo plano con PWA cerrada; push y garantías nativas requieren prueba física y trabajo de SL-12. No PROD.

## Segundo incremento
Migración propuesta `20261210174000_time_focus_v1`: sesiones inmutables por propietario, recordatorios privados únicos/diarios/semanales con zona IANA, vista invoker de vencimientos, recibos idempotentes, preferencias de enfoque/descanso y avisos. Guardado explícito y comprobación de registros exactos; cancelación y confirmación. Ventana de siete fechas locales para recurrencias, aviso único pendiente hasta reconocer. Sin push ni entrega garantizada al cerrar; falta evaluación DST, E2E, sincronización avanzada y revisión de plataforma. DEV todavía sin aplicación permanente.
