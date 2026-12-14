// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
#include <sys/wait.h>
#include <unistd.h>
#include <string.h>
#include <assert.h>
#define ESC_MAX 4096
#define ESC_PATH 96
static const uint8_t esc_actions[]={ACT_NAV_DOWN,ACT_SELECT,ACT_CONTEXT,ACT_QUICK,ACT_DIGIT_1};
typedef struct { unsigned char path[ESC_PATH]; unsigned len; } esc_path;
typedef struct { char key[256]; unsigned scr,arg,focus,count,depth,flags; unsigned dim,back_same; } esc_result;
static esc_path esc_queue[ESC_MAX];
static char esc_seen[ESC_MAX][256];
static bool esc_screens[SCR_COUNT];
static void esc_assert(bool ok,const char *why) {
 if (!ok) { fprintf(stderr,"FAIL %s screen=%s arg=%u focus=%u depth=%u toast=%s\n",why,screen.screen,ui_frame()->arg,screen.focus,screen.depth,screen.toast); exit(2); }
}
static void esc_bounds(void) {
 draw(); const ui_scr_def_t *d=ui_scr[ui_frame()->scr];
 esc_assert(screen.depth<6,"stack bounds");
 if (d->flags&SF_LIST) esc_assert(screen.count ? screen.focus<screen.count : screen.focus==0,"focus bounds");
}
static void esc_probe(const esc_path *p,int fd) {
 ui_app_status_t prior=screen; unsigned prior_scr=ui_frame()->scr;
 for(unsigned i=0;i<p->len;i++) { prior=screen; prior_scr=ui_frame()->scr; logical(esc_actions[p->path[i]],GESTURE_PRESS); esc_bounds(); }
 esc_result r={0};
 r.scr=ui_frame()->scr; r.arg=ui_frame()->arg; r.focus=screen.focus; r.count=screen.count;
 r.depth=screen.depth; r.flags=ui_scr[r.scr]->flags;
 snprintf(r.key,sizeof r.key,"%u:%u:%u:%u:%u:%s:%u:%u",r.scr,r.arg,r.focus,r.count,r.depth,ui_filter_text(),sm.view.channel_number,ui_st.locked);
 // Each escape check starts at exactly this reached UI state.
 pid_t sub=fork(); esc_assert(sub>=0,"fork");
 if (!sub) {
  logical(ACT_BACK,GESTURE_LONG); esc_bounds();
  esc_assert(screen.depth==0 && ui_frame()->scr==SCR_HOME,"long Back reaches Home in idle unlocked fixture");
  _exit(0);
 }
 int st; waitpid(sub,&st,0); esc_assert(WIFEXITED(st)&&WEXITSTATUS(st)==0,"long Back child");
 sub=fork(); esc_assert(sub>=0,"fork");
 if (!sub) {
  const ui_scr_def_t *before=ui_scr[r.scr];
  bool ordinary=(before->flags&SF_LIST) && !before->key && !ui_filter_text()[0] && ui_st.banner.kind==UI_BANNER_NONE;
  logical(ACT_BACK,GESTURE_PRESS); esc_bounds();
  if(ordinary && r.depth>0) {
   esc_assert(screen.depth==r.depth-1,"ordinary list Back pops one level");
   if(r.depth==prior.depth+1) esc_assert(ui_frame()->scr==prior_scr && screen.focus==prior.focus,"Back restores parent selection");
  }
  // Editors/filter/dirty-confirmation can consume Back before popping.
  esc_assert(screen.depth<=r.depth+1,"short Back depth bounded");
  if(screen.depth==r.depth && r.depth>0)
   printf("BACK-CONSUMED screen=%s arg=%u focus=%u toast=%s\n",screen.screen,r.arg,r.focus,screen.toast);
  if(screen.depth>r.depth)
   printf("BACK-CONFIRM screen=%s from=%s\n",screen.screen,ui_scr[r.scr]->name);
  fflush(stdout); _exit(0);
 }
 waitpid(sub,&st,0); esc_assert(WIFEXITED(st)&&WEXITSTATUS(st)==0,"short Back child");
 const ui_scr_def_t *d=ui_scr[r.scr];
 if((d->flags&SF_LIST) && r.count && d->item) {
  ui_item_t it={0}; d->item(r.focus,&it);
  if(it.flags&UI_ITEM_DIM) {
   r.dim=1; logical(ACT_SELECT,GESTURE_PRESS); esc_bounds();
   printf("DIM screen=%s arg=%u row=%u label=%s outcome=%s depth=%u toast=%s\n",d->name,r.arg,r.focus,it.label,screen.screen,screen.depth,screen.toast);
   // DIM is advisory: Position opens its status even without a fix.
   // Keep the response as evidence instead of imposing a universal no-op.
   esc_assert(screen.depth<6,"dim response stays bounded");
  }
 }
 esc_assert(write(fd,&r,sizeof r)==sizeof r,"write result");
 _exit(0);
}
int main(int argc,char **argv) {
 setvbuf(stdout,NULL,_IOLBF,0);
 bool mono=argc>1 && atoi(argv[1]); prepare(mono,true);
 unsigned queued=1,visited=0,duplicates=0,dim=0,maxdepth=0,cut=0;
 for(unsigned q=0;q<queued;q++) {
  int fds[2]; esc_assert(pipe(fds)==0,"pipe"); pid_t child=fork(); esc_assert(child>=0,"fork");
  if(!child) { close(fds[0]); esc_probe(&esc_queue[q],fds[1]); }
  close(fds[1]); esc_result r; ssize_t got=read(fds[0],&r,sizeof r); close(fds[0]);
  int st; waitpid(child,&st,0);
  esc_assert(WIFEXITED(st)&&WEXITSTATUS(st)==0 && got==sizeof r,"replay child");
  bool old=false; for(unsigned i=0;i<visited;i++) if(!strcmp(esc_seen[i],r.key)) {old=true;break;}
  if(old) {duplicates++;continue;}
  strcpy(esc_seen[visited++],r.key); esc_screens[r.scr]=true; dim+=r.dim;
  if(r.depth>maxdepth) maxdepth=r.depth;
  printf("STATE layout=%s name=%s arg=%u focus=%u rows=%u depth=%u path=",mono?"128x64x1":"160x120x16",ui_scr[r.scr]->name,r.arg,r.focus,r.count,r.depth);
  for(unsigned i=0;i<esc_queue[q].len;i++) printf("%u",esc_queue[q].path[i]);
  puts("");
  if(esc_queue[q].len==ESC_PATH) {cut++;continue;}
  for(unsigned a=0;a<LEN(esc_actions);a++) {
   // Typing is one digit; enumerate its resulting editor/filter, not arbitrary strings.
   if(a==4 && (r.scr!=SCR_HOME && !(r.flags&SF_FILTER))) continue;
   if(a==0 && !(r.flags&SF_LIST)) continue;
   if(a==3 && r.scr==SCR_QUICK) continue;
   if(queued==ESC_MAX) {cut++;continue;}
   esc_queue[queued]=esc_queue[q]; esc_queue[queued].path[esc_queue[queued].len++]=a; queued++;
  }
 }
 for(unsigned i=0;i<SCR_COUNT;i++) printf("%s %s\n",esc_screens[i]?"REACHED":"OMITTED",ui_scr[i]?ui_scr[i]->name:"unconfigured");
 printf("PASS escape layout=%s states=%u replays=%u duplicates=%u dim=%u maxdepth=%u cut=%u\n",mono?"mono":"color",visited,queued,duplicates,dim,maxdepth,cut);
 return 0;
}
