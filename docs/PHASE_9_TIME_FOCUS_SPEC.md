# SL-09 — Tiempo y concentración
Estado: EN DESARROLLO. Base certificada SL-08 ed307c4.

## Primer incremento
Módulo Más > Tiempo y concentración. Temporizador, cronómetro, Deep Work y descanso con pausa/reanudación, cálculo por marcas horarias, recuperación local, finalización idempotente, historial local por perfil y preparación explícita del siguiente descanso/enfoque. La pausa no contabiliza tiempo ausente. No hay escritura en Agenda ni en espacios compartidos. El registro local no es sincronización ni garantía de entrega; multi-pestaña, reloj del dispositivo y eliminación de almacenamiento siguen siendo límites.

## Pendientes de fase
- Persistencia privada en DEV, RLS y pruebas multiidentidad; sesiones, revisión y ciclos configurables, vínculos explícitos con tareas.
- Alarmas/recordatorios, recurrencia con zona IANA, preferencias y ocurrencias/recibos idempotentes; avisos privados, consentimiento, cancelación y reprogramación.
- Pruebas de navegador, recuperación real, límites por plataforma, certificación Preview/CI exacta, DEV, merge y post-merge.
- No prometer alarmas críticas ni ejecución en segundo plano con PWA cerrada; push y garantías nativas requieren prueba física y trabajo de SL-12. No PROD.
