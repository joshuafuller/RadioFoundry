
int main(void){
 board.power_count=nondet_u8(); __CPROVER_assume(board.power_count>0&&board.power_count<=8);
 snap_t s={nondet_bool(),nondet_u8(),nondet_u8()};
 __CPROVER_assume(s.power<board.power_count&&s.squelch<=9);
 channel_t c={nondet_u8(),0,nondet_bool()};
 ui_dual_pane_t p={nondet_bool(),nondet_u8(),{0},{0}};
 pane_levels(&p,&s,&c);
 bool pw=!c.bcast&&!p.am&&(s.visited||c.power<board.power_count);
 assert((p.power[0]!=0)==pw);
 if(pw)assert(p.power[0]=='A'+(s.visited?s.power:c.power));
 bool sq=!c.bcast&&p.mode==RADIO_MODE_FM&&s.visited;
 assert((p.squelch[0]!=0)==sq);
 if(sq){assert(p.squelch[0]=='S'&&p.squelch[1]=='Q'&&p.squelch[2]=='0'+s.squelch&&p.squelch[3]==0);}
}
