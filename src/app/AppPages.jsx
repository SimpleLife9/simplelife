import {useEffect,useState} from 'react';
import {StatisticsPage} from '../features/statistics/StatisticsPage.jsx';
import {ProgressPage} from '../features/progress/ProgressPage.jsx';
import {TrainingPage} from '../features/training/TrainingPage.jsx';
import {HabitsPage} from '../features/habits/HabitsPage.jsx';
import {PersonalSearchPage} from '../features/life/PersonalSearchPage.jsx';
import { TodayPage } from '../features/today/TodayPage.jsx';
import { AgendaPage } from '../features/agenda/AgendaPage.jsx';
import { InboxPage } from '../features/inbox/InboxPage.jsx';
import { GoalsPage } from '../features/goals/GoalsPage.jsx';
import { ProjectsPage } from '../features/projects/ProjectsPage.jsx';
import { TasksPage } from '../features/tasks/TasksPage.jsx';
import { NotesPage } from '../features/notes/NotesPage.jsx';
import { ListsPage } from '../features/lists/ListsPage.jsx';
import { FocusPage } from '../features/focus/FocusPage.jsx';
import { AriaContextPage } from '../features/aria/AriaContextPage.jsx';
import { SpacesPage } from '../features/spaces/SpacesPage.jsx';

export function AppPages({
  activePage,
  morePage,
  profile,
  refreshKey,
  runAction,
  busy,
  setActivePage,
  setMorePage,
}) {
  const [agendaDraft,setAgendaDraft]=useState(null);
  const [searchTarget,setSearchTarget]=useState(null);
  const openSearchResult=row=>{
    const page=['area','goal','subgoal'].includes(row.kind)?'goals':['project','milestone'].includes(row.kind)?'projects':'more';
    const section=row.kind==='task'?'tasks':row.kind==='note'?'notes':row.kind==='habit'?'habits':['exercise','routine','workout'].includes(row.kind)?'training':['list','list_item'].includes(row.kind)?'lists':null;
    setSearchTarget({ownerId:profile.id,page,section,row});if(section)setMorePage(section);setActivePage(page);
  };
  useEffect(()=>{if(searchTarget&&(searchTarget.ownerId!==profile.id||searchTarget.page!==activePage||(activePage==='more'&&searchTarget.section!==morePage)))setSearchTarget(null);},[profile.id,activePage,morePage,searchTarget]);
  const target=searchTarget?.ownerId===profile.id&&searchTarget.page===activePage&&(activePage!=='more'||searchTarget.section===morePage)?searchTarget.row:null;
  const [habitTarget,setHabitTarget]=useState(null);
  const openHabits=(id=null)=>{setHabitTarget(id?{ownerId:profile.id,id}:null);setMorePage('habits');setActivePage('more');};
  useEffect(()=>{if(activePage!=='more'||morePage!=='habits')setHabitTarget(null);},[activePage,morePage]);
  const openProgress=()=>{setMorePage('progress');setActivePage('more');};
  const openPlannerAgenda=(draft=null)=>{setAgendaDraft(draft&&draft.ownerId===profile?.id?draft:null);setActivePage('agenda');};
  return (
    <>
      {activePage === 'agenda' && <AgendaPage profile={profile} refreshKey={refreshKey} runAction={runAction} busy={busy} plannerDraft={agendaDraft?.ownerId===profile?.id?agendaDraft:null} consumePlannerDraft={()=>setAgendaDraft(null)} openHabits={openHabits} />}
      {activePage === 'today' && <TodayPage profile={profile} refreshKey={refreshKey} runAction={runAction} busy={busy} setActivePage={setActivePage} setMorePage={setMorePage} openPlannerAgenda={openPlannerAgenda} openHabits={openHabits} openProgress={openProgress} />}
      {activePage === 'inbox' && <InboxPage profile={profile} refreshKey={refreshKey} runAction={runAction} busy={busy} setActivePage={setActivePage} setMorePage={setMorePage} />}
      {activePage === 'goals' && <GoalsPage initialRecord={target} profile={profile} refreshKey={refreshKey} runAction={runAction} busy={busy} />}
      {activePage === 'projects' && <ProjectsPage initialRecord={target} profile={profile} refreshKey={refreshKey} runAction={runAction} busy={busy} setActivePage={setActivePage} setMorePage={setMorePage} />}
      {activePage === 'spaces' && <SpacesPage profile={profile} refreshKey={refreshKey} runAction={runAction} busy={busy} />}
      {activePage === 'more' && morePage === 'focus' && <FocusPage key={profile.id} profile={profile} />}
      {activePage === 'more' && morePage === 'aria' && <AriaContextPage key={profile.id} profile={profile} onOpen={openSearchResult} />}
      {activePage === 'more' && morePage === 'tasks' && <TasksPage initialRecord={target} profile={profile} refreshKey={refreshKey} runAction={runAction} busy={busy} />}
      {activePage === 'more' && morePage === 'notes' && <NotesPage initialRecord={target} profile={profile} refreshKey={refreshKey} runAction={runAction} busy={busy} />}
      {activePage === 'more' && morePage === 'statistics' && <StatisticsPage key={profile.id} profile={profile} refreshKey={refreshKey} runAction={runAction} busy={busy}/>}
      {activePage === 'more' && morePage === 'progress' && <ProgressPage key={profile.id} profile={profile} refreshKey={refreshKey} runAction={runAction} busy={busy} onOpen={openSearchResult}/>}
      {activePage === 'more' && morePage === 'training' && <TrainingPage key={profile.id} initialRecord={target} profile={profile} refreshKey={refreshKey} runAction={runAction} busy={busy}/>}
      {activePage === 'more' && morePage === 'habits' && <HabitsPage key={profile.id} initialHabitId={target?.kind==='habit'?target.record_id:habitTarget?.ownerId===profile.id?habitTarget.id:null} profile={profile} refreshKey={refreshKey} runAction={runAction} busy={busy}/>}
      {activePage === 'more' && morePage === 'search' && <PersonalSearchPage key={profile.id} profile={profile} onOpen={openSearchResult}/>}
      {activePage === 'more' && morePage === 'lists' && <ListsPage initialRecord={target} profile={profile} refreshKey={refreshKey} runAction={runAction} busy={busy} setActivePage={setActivePage} setMorePage={setMorePage} />}
    </>
  );
}
