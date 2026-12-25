// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
#include "fixture.h"
extern uint32_t nondet_u(void);
extern bool nondet_b(void);
extern position_cfg_t nondet_cfg(void);
static nmea_fix_t sentence;
bool nmea_parse(const char *s,size_t n,nmea_fix_t *out) { *out=sentence; return true; }
static void sources(void) {
    uint32_t now=nondet_u(), ag=nondet_u(), ah=nondet_u();
    __CPROVER_assume(ag<0x80000000u && ah<0x80000000u);
    position_init();
    bool fixed=nondet_b(), has_alt=nondet_b();
    p.cfg.pref=nondet_u();
    __CPROVER_assume(p.cfg.pref<POSITION_PREF_COUNT);
    p.cfg.fix_lat=fixed?111:0;
    p.cfg.fix_alt_m=has_alt?321:INT16_MIN;
    p.gps.valid=nondet_b(); p.host.valid=nondet_b();
    p.gps.f.ms=now-ag; p.host.f.ms=now-ah;
    p.gps.f.lat=222; p.host.f.lat=333;
    p.host.f.alt_m=nondet_b()?POSITION_ALT_NONE:555;
    p.gps.f.alt_m=nondet_b()?POSITION_ALT_NONE:999;
    unsigned pref=p.cfg.pref;
    bool gps=p.gps.valid && ag<60000 && (pref==POSITION_AUTO || pref==POSITION_GPS);
    bool host=p.host.valid && ah<60000 && (pref==POSITION_AUTO || pref==POSITION_HOST);
    bool saved=fixed && (pref==POSITION_AUTO || pref==POSITION_FIXED);
    unsigned want=gps?POSITION_SRC_GPS:host?POSITION_SRC_HOST:saved?POSITION_SRC_FIXED:POSITION_SRC_NONE;
    int32_t lat,lon;
    uint32_t err;
    bool dmr;
    position_fix_t raw={0}, report_fix={0}, sat={0};
    assert(position_fix(&raw,now)==want);
    assert(position_report(&report_fix,&err,now)==want);
    assert(position_now(&lat,&lon,&err,&dmr,now)==(want!=POSITION_SRC_NONE));
    if(want) {
        assert(raw.lat==(gps?222:host?333:111));
        assert(report_fix.lat==raw.lat && lat==raw.lat && lon==raw.lon);
    }
    unsigned s=position_fix_for_satellite(&sat,now);
    bool lost=want!=POSITION_SRC_NONE && raw.alt_m!=POSITION_ALT_NONE &&
              (s==POSITION_SRC_NONE || sat.alt_m==POSITION_ALT_NONE);
#ifdef DESIRED
    __CPROVER_assert(!lost,"satellite preserves usable selected position");
#else
    assert(lost==(want==POSITION_SRC_HOST && raw.alt_m!=POSITION_ALT_NONE && saved && !has_alt));
    if (want!=POSITION_SRC_NONE && raw.alt_m==POSITION_ALT_NONE && fixed && has_alt)
        assert(s==POSITION_SRC_FIXED && sat.alt_m==321);
#endif
}
static void expiry(void) {
    uint32_t t=nondet_u(), delta=nondet_u(), later=nondet_u(), d,u;
    __CPROVER_assume(delta>=0x40000000u && delta<0x80000000u);
    position_init();
    p.gps.valid=p.gps.utc_date_valid=p.gps.utc_time_valid=p.gps_heard=true;
    p.gps.f.ms=p.gps.utc_date_ms=p.gps.utc_time_ms=p.gps_heard_ms=t;
    p.host=p.gps;
    position_tick(t+delta);
    position_fix_t f;
    position_gps_t info;
    assert(position_fix(&f,later)==POSITION_SRC_NONE);
    assert(!position_utc_fields(&d,&u,later) && !position_gps(&info,later));
    assert(!p.host.valid && !p.host.utc_date_valid && !p.host.utc_time_valid);
}
static void persistence(void) {
    position_cfg_t c=nondet_cfg(), got;
    // Give C bool fields their normal representations, including in aggregate nondeterminism.
    c.dmr_gps=(nondet_u() & 1u)!=0; c.ysf_gps=(nondet_u() & 1u)!=0;
    uint8_t misc=nondet_u(), flags=nondet_u();
    nv.aprs_misc=misc; nv.aprs_flags2=flags;
    position_set_cfg(&c,0);
    position_load(&nv);
    position_get_cfg(&got);
    assert(got.fix_lat==c.fix_lat && got.fix_lon==c.fix_lon && got.fix_alt_m==c.fix_alt_m);
    assert(got.ambiguity==(c.ambiguity>4?4:c.ambiguity));
    assert(got.pref==(c.pref>=POSITION_PREF_COUNT?POSITION_AUTO:c.pref));
    assert(got.ysf_gps==c.ysf_gps && got.dmr_gps==c.dmr_gps);
    assert(((misc^nv.aprs_misc)&0xf)==0);
    assert(((flags^nv.aprs_flags2)&~(SETTINGS_APRS2_DMR_GPS|SETTINGS_APRS2_YSF_GPS))==0);
}
static void restart(void) {
    uint32_t t=nondet_u();
    int32_t alt=(int16_t)nondet_u();
    __CPROVER_assume(alt>=-500 && alt<=9000);
    position_init();
    sentence=(nmea_fix_t){.fix=true,.kind=NMEA_GGA,.lat=480000000,.alt_dm=alt*10};
    position_nmea("",0,true,t);
    position_gps_enable(false);
    assert(!position_save_gps(t));
    position_gps_enable(true);
    sentence=(nmea_fix_t){.fix=true,.kind=NMEA_RMC,.lat=410000000,.alt_dm=INT32_MIN};
    position_nmea("",0,true,t+86400000u);
    assert(position_save_gps(t+86400000u) && nv.aprs_lat==410000000);
#ifdef DESIRED
    __CPROVER_assert(nv.aprs_alt_m==INT16_MIN,"GPS restart excludes prior altitude");
#else
    assert(nv.aprs_alt_m==alt);
#endif
}
static void endpoints(void) {
    int a=nondet_b()?1:-1, b=nondet_b()?1:-1;
    int32_t lat=a*900000000,lon=b*1800000000;
    uint32_t err;
    p.cfg.ambiguity=nondet_u();
    __CPROVER_assume(p.cfg.ambiguity<=4);
    position_blur(&lat,&lon,POSITION_SRC_FIXED,&err);
#ifdef DESIRED
    __CPROVER_assert(a*lat<=900000000 && b*lon<=1800000000,"blur respects geographic endpoints");
#else
    assert((a*lat>900000000)==(p.cfg.ambiguity!=0));
    assert((b*lon>1800000000)==(p.cfg.ambiguity!=0));
#endif
}
int main(void) {
    sources(); expiry(); persistence(); restart(); endpoints();
}
