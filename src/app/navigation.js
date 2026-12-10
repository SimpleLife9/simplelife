export const NAV = [
  { id: 'today', label: 'Hoy', icon: '☀️' },
  { id: 'agenda', label: 'Agenda', icon: '◷' },
  { id: 'inbox', label: 'Inbox', icon: '↳' },
  { id: 'goals', label: 'Objetivos', icon: '◎' },
  { id: 'projects', label: 'Proyectos', icon: '▤' },
  { id: 'spaces', label: 'Espacios', icon: '⌂' },
  { id: 'more', label: 'Más', icon: '•••' },
];

export function getPageTitle(activePage, morePage) {
  if (activePage === 'more' && morePage === 'aria') return 'ARIA';
  return activePage === 'today'
    ? 'Hoy'
    : activePage === 'agenda'
      ? 'Agenda'
      : activePage === 'inbox'
        ? 'Inbox'
      : activePage === 'goals'
        ? 'Objetivos'
        : activePage === 'projects'
          ? 'Proyectos'
      : activePage === 'spaces'
        ? 'Espacios compartidos'
          : morePage === 'focus' ? 'Tiempo y concentración' : morePage === 'tasks' ? 'Tareas' : morePage === 'notes' ? 'Notas e ideas' : morePage === 'search' ? 'Buscar' : morePage === 'habits' ? 'Hábitos' : morePage === 'training' ? 'Entrenamiento' : morePage === 'progress' ? 'Progreso' : morePage === 'statistics' ? 'Estadísticas' : 'Listas';
}

export function getPageDescription(activePage, morePage) {
  if (activePage === 'agenda') return 'Tus compromisos, tu tiempo y tu día en un solo lugar.';
  if (activePage === 'inbox') return 'Captura primero. Organiza después.';
  if (activePage === 'goals') return 'Conecta lo que quieres con la vida que estás construyendo.';
  if (activePage === 'projects') return 'Resultados concretos, organizados en proyectos.';
  if (activePage === 'spaces') return 'Coordina tareas y listas con personas a quienes invites.';
  if (morePage === 'focus') return 'Gestiona sesiones de enfoque, descansos y tiempo medido.';
  if (morePage === 'aria') return 'Consulta el contexto que elijas de tu cuenta.';
  if (morePage === 'tasks') return 'Acciones claras, con prioridad y contexto.';
  if (morePage === 'statistics') return 'Resultados, evidencias e indicadores de tu vida.';
  if (morePage === 'progress') return 'Explora tus requisitos, rutas y oportunidades sin duplicar elementos.';
  if (morePage === 'training') return 'Rutinas, ejercicios, series y evolución real de tu entrenamiento.';
  if (morePage === 'habits') return 'Construye constancia con registros reales, descansos y cambios de ritmo.';
  if (morePage === 'search') return 'Encuentra registros de tu espacio personal.';
  if (morePage === 'notes') return 'Un lugar para conservar ideas y pensamientos.';
  return 'Elementos sencillos que puedes organizar y compartir más adelante.';
}
