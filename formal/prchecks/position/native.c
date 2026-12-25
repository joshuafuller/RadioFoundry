// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
#include "fixture.h"
#include <stdio.h>
#include "utc.h"
static bool scan_accepts(uint32_t now_ms)
{
    position_fix_t fix;
    uint32_t date_ddmmyy, utc_hms;
    int64_t utc_s;
    // Actual scan prerequisite expression from satellite/service.c.
#include "gate.h"
        return false;
    }
    return true;
}
static const char *gga="GPGGA,123519,4807.038,N,01131.000,E,1,08,0.9,545.4,M,46.9,M,,";
static const char *rmc="GPRMC,123519,A,4807.038,N,01131.000,E,022.4,084.4,231226,003.1,W";
static const char *other="GPRMC,123521,A,4100.000,N,07800.000,W,022.4,084.4,241226,003.1,W";
static void feed(const char *body, bool gps, uint32_t t)
{
    char buf[96];
    unsigned chk=0;
    for (const char *s=body; *s; ++s) chk^=(unsigned char)*s;
    int n=snprintf(buf,sizeof buf,"$%s*%02X",body,chk);
    nmea_fix_t msg;
    assert(n>0 && (size_t)n<sizeof buf && nmea_parse(buf,n,&msg) && msg.fix);
    position_nmea(buf,n,gps,t);
}
int main(void)
{
    const uint32_t t=UINT32_MAX-16;
    uint32_t d,u,err;
    position_fix_t general,sat;
    position_cfg_t cfg={.pref=POSITION_AUTO,.fix_lat=100000000,.fix_lon=200000000,.fix_alt_m=INT16_MIN};
    position_init();
    position_set_cfg(&cfg,t);
    feed(rmc,false,t);
    feed(gga,false,t);
    assert(position_utc_fields(&d,&u,t+25) && d==231226 && u==123519);
    assert(position_fix(&general,t+25)==POSITION_SRC_HOST && general.alt_m==545);
    assert(position_report(&general,&err,t+25)==POSITION_SRC_HOST && general.alt_m==545);
    assert(position_fix_for_satellite(&sat,t+25)==POSITION_SRC_FIXED && sat.alt_m==POSITION_ALT_NONE);
    assert(!scan_accepts(t+25));
    cfg.pref=POSITION_HOST;
    position_set_cfg(&cfg,t+25);
    assert(scan_accepts(t+25));
    assert(!scan_accepts(t+60000));
    puts("valid host with altitude + fixed without altitude: Auto scan refused, Computer accepted");
    cfg.pref=POSITION_AUTO;
    position_set_cfg(&cfg,t+25);
    feed(gga,true,t+25);
    assert(scan_accepts(t+25));
    position_init();
    feed(rmc,false,t);
    feed(gga,false,t);
#ifndef BEFORE
    position_tick(t+0x40000000u);
    assert(!scan_accepts(t+0x80000000u));
    puts("expired host after clock half-range: still expired");
#else
    assert(scan_accepts(t+0x80000000u));
    puts("before #1505: old host reappears after clock half-range");
#endif
    for(int history=0;history<=1;++history) {
        position_init();
        if(history) feed(gga,true,t);
        position_gps_enable(false);
        assert(!position_save_gps(t));
        position_gps_enable(true);
        feed(other,true,t+86400000u);
        assert(position_save_gps(t+86400000u));
        assert(nv.aprs_lat==410000000 && nv.aprs_lon==-780000000);
        assert(nv.aprs_alt_m==(history?545:INT16_MIN));
        printf("GPS off/on then next-day RMC only: previous GGA=%d saved altitude=%d (-32768 means unknown)\n",history,nv.aprs_alt_m);
    }
    for(int sign=-1;sign<=1;sign+=2) for(int k=0;k<=4;++k) {
        position_init();
        cfg.fix_lat=sign*900000000;
        cfg.fix_lon=sign*1800000000;
        cfg.ambiguity=k;
        position_set_cfg(&cfg,t);
        assert(position_report(&general,&err,t)==POSITION_SRC_FIXED);
        assert((sign*general.lat>900000000)==(k!=0));
        assert((sign*general.lon>1800000000)==(k!=0));
        if (k==4) printf("report at extremes (1e-7 deg) ambiguity 4: %d %d\n",general.lat,general.lon);
    }
}
