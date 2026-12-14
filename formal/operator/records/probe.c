// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
// Appended to the existing operator fixture; all radio/UI/storage code is pinned upstream C.
static void row(const char *label)
{
 const ui_scr_def_t *s=ui_scr[ui_frame()->scr];
 for (unsigned i=0;i<s->count();i++) {
  ui_frame()->focus=i;
  if (!strcmp(ui_app_focus_label(),label)) return;
 }
 printf("missing row: %s screen=%s\n",label,s->name);
 CHECK(false);
}
static void choose(const char *label) { row(label); logical(ACT_SELECT,GESTURE_PRESS); }
static void fields(const char *label,uint16_t n)
{
 channel_t ch={0}; bool exists=codeplug_channel(n,&ch);
 printf("%s n=%u exists=%d power=%u contact=%u ts=%u cc=%u\n",label,n,exists,ch.power,ch.contact,ch.timeslot,ch.color_code);
}
static void edit_fields(void)
{
 choose("Power"); logical(ACT_NAV_DOWN,GESTURE_PRESS); logical(ACT_SELECT,GESTURE_PRESS);
 choose("Timeslot");
 choose("Color code"); logical(ACT_DIGIT_9,GESTURE_PRESS); logical(ACT_SELECT,GESTURE_PRESS);
 choose("TX contact");
 bool found=false;
 for (unsigned i=0;i<ui_filter_count();i++) if (ui_filter_raw(i)==3) { ui_frame()->focus=i; found=true; break; }
 CHECK(found); logical(ACT_SELECT,GESTURE_PRESS);
}
static bool wanted(const channel_t *ch) { return ch->power==1 && ch->contact==3 && ch->timeslot==2 && ch->color_code==9; }
int main(int argc,char **argv)
{
 CHECK(argc==5);
 bool mono=atoi(argv[1]), fresh=atoi(argv[2]), fail=atoi(argv[3]); int schedule=atoi(argv[4]);
 prepare(mono,true);
 channel_t originals[NCH+1]; bool oldused[NCH+1];
 memcpy(originals,chans,sizeof chans); memcpy(oldused,used,sizeof used);
 ui_push(SCR_CHANNEL,4); wait_ms(50); edit_fields();
 CHECK(cp_writes==0 && !storage_job_busy());
 // Before saving, all four changed fields belong only to the UI draft.
 CHECK(!memcmp(&originals[4],&chans[4],sizeof(channel_t)));
 if (schedule==3 || schedule==4) {
  logical(ACT_BACK,schedule==3?GESTURE_LONG:GESTURE_PRESS);
  if (schedule==4) {
   CHECK(ui_frame()->scr==SCR_DISCARD && ui_frame()->focus==0);
   logical(ACT_BACK,GESTURE_PRESS); CHECK(ui_frame()->scr==SCR_CHANNEL);
   logical(ACT_BACK,GESTURE_PRESS); choose("Yes, discard");
  }
  CHECK(!storage_job_busy() && cp_writes==0);
  CHECK(!memcmp(originals,chans,sizeof chans) && !memcmp(oldused,used,sizeof used));
  printf("CANCEL layout=%d mode=%d stored unchanged\n",mono,schedule);
  printf("checks=%d failures=%d\n",checks,failures); return failures!=0;
 }
 if(fresh) choose("Save as new channel"); else logical(ACT_SELECT,GESTURE_LONG);
 uint16_t target=fresh?3:4;
 draw(); show("queued");
 CHECK(storage_job_busy() && cp_writes==0 && ui_frame()->arg==target);
 CHECK(strstr(screen.toast,fresh?"Saved as channel 3":"Saved channel 4")!=NULL);
 CHECK(!memcmp(originals,chans,sizeof chans) && !memcmp(oldused,used,sizeof used));
 if(schedule==1) {
  // Change selected memory and zone while the editor's captured job remains queued.
  req(RREQ_ZONE,1); run(100); CHECK(sm.view.channel_number==6);
 } else if(schedule==2) {
  // A newer UI working-copy edit must remain distinct from the queued snapshot.
  choose("Color code"); logical(ACT_DIGIT_7,GESTURE_PRESS); logical(ACT_SELECT,GESTURE_PRESS);
 }
 cp_write_fails=fail;
 storage_job_poll(); wait_ms(100); draw(); show("completed");
 CHECK(!storage_job_busy());
 channel_t stored={0}; bool exists=codeplug_channel(target,&stored);
 fields("stored-after-job",target); fields("original-after-job",4);
 if(fail) {
  CHECK(cp_writes==0 && !memcmp(originals,chans,sizeof chans) && !memcmp(oldused,used,sizeof used));
  CHECK(strstr(screen.toast,"not saved")!=NULL);
  // Diagnostic only: observe whether retry starts a job after failure, with no further edit.
  cp_write_fails=false;
  logical(ACT_SELECT,GESTURE_LONG); draw(); show("retry");
  printf("RETRY queued=%d target=%u fresh=%d newer=%d\n",storage_job_busy(),ui_frame()->arg,fresh,schedule==2);
  if(storage_job_busy()) { storage_job_poll(); wait_ms(100); }
 } else {
  CHECK(exists && wanted(&stored) && cp_writes==1);
  for(unsigned n=1;n<=NCH;n++) if(n!=target) CHECK(!memcmp(&originals[n],&chans[n],sizeof(channel_t)) && oldused[n]==used[n]);
  if(schedule==2) {
   // Saving again captures the newer draft, not the completed job's CC 9.
   logical(ACT_SELECT,GESTURE_LONG); CHECK(storage_job_busy()); storage_job_poll(); wait_ms(100);
   CHECK(chans[target].color_code==7); printf("NEWER draft survived completion and saved cc=7\n");
  }
  codeplug_reload(); wait_ms(100);
  ui_go_home(); ui_push(SCR_CHANNEL,target); wait_ms(50); draw(); show("editor-reopened");
  stored=(channel_t){0}; CHECK(codeplug_channel(target,&stored));
  CHECK(stored.power==1 && stored.contact==3 && stored.timeslot==2 && stored.color_code==(schedule==2?7:9));
  // A host radio/settings reboot retains fixture records. It does not emulate flash codeplug durability.
  reboot(); fields("host-reboot",target);
  if(!fresh && schedule!=1) {
   CHECK(sm.view.channel_number==4 && sm.view.power==1);
   CHECK(sm.view.dmr.ts==2 && sm.view.dmr.cc==(schedule==2?7:9));
   CHECK(applied.talk_target.id==9 && !applied.talk_target.private_call);
  }
 }
 printf("CASE layout=%d new=%d fail=%d schedule=%d checks=%d failures=%d\n",mono,fresh,fail,schedule,checks,failures);
 return failures!=0;
}
