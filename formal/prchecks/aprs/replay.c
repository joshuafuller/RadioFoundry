// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
#include <assert.h>
#include <stdio.h>
#include <string.h>
#include "aprs/aprs_int.h"
#include "parser.inc"
aprs_state_t aprs_s;
static unsigned queued;
static char reply_id[6];
#define MSG_DUP_MS 30000u
#define K_ACK 3
static void addr_text(const ax25_addr_t *a, char *s) { memset(s, 0, 10); strcpy(s, a->call); }
const char *aprs_path_text(uint8_t path) { (void)path; return ""; }
size_t aprs_build_ack(const char *to, const char *id, bool reject, char *out, size_t max)
{
    assert(!strcmp(to,"SENDER")); assert(!reject); assert(max > 0);
    strcpy(reply_id,id); out[0]='!'; return 1;
}
static bool queue_frame(uint8_t kind, const char *path, const char *info, size_t n)
{ assert(kind == K_ACK && !*path && *info == '!' && n == 1); ++queued; return true; }
#include "receiver.inc"
static void reset(void)
{
    memset(&aprs_s,0,sizeof(aprs_s)); queued=0; reply_id[0]=0;
    strcpy(aprs_s.me.call,"N0CALL"); aprs_s.now=1234;
    aprs_s.out.active=true; strcpy(aprs_s.out.to,"SENDER"); strcpy(aprs_s.out.msgno,"42");
}
static void deliver(const char *text, const char *to)
{
    char wire[100]; snprintf(wire,sizeof(wire),":%-9s:%s",to,text);
    aprs_parsed_t p={0}; parse_message(wire,strlen(wire),&p);
    ax25_frame_t f={0}; strcpy(f.src.call,"SENDER"); message_in(&f,&p);
}
int main(void)
{
    const char *texts[]={"acknowledged{42","rejoin at 5pm{42","ack42x{42","rej42 rest{42"};
    unsigned lost=0;
    for (unsigned i=0;i<sizeof(texts)/sizeof(texts[0]);++i) {
        reset(); deliver(texts[i],"N0CALL");
#ifdef BEFORE
        if (!aprs_s.nmsg && !queued) ++lost;
#else
        assert(aprs_s.nmsg==1 && queued==1 && aprs_s.v.msg_serial==1);
        assert(aprs_s.v.last_msg_ms==1234 && !strcmp(aprs_s.v.last_msg_from,"SENDER"));
        assert(!strcmp(reply_id,"42") && !strcmp(aprs_s.msgs[0].msgno,"42"));
        assert(strlen(aprs_s.msgs[0].text)==strlen(texts[i])-3);
        assert(!memcmp(aprs_s.msgs[0].text,texts[i],strlen(texts[i])-3));
        assert(aprs_s.out.active && !aprs_s.out.acked);
        deliver(texts[i],"N0CALL");
        assert(aprs_s.nmsg==1 && queued==2 && aprs_s.v.msg_serial==1);
#endif
    }
#ifdef BEFORE
    assert(lost==4); printf("before: all four ordinary numbered texts lost; no reply queued\n");
#else
    (void)lost;
    printf("after: four texts stored, serial advanced, replies queued; retries deduplicated and re-acked\n");
#endif
    const char *controls[]={"ack42","rej42","ack42 \r\n","rej42}99"};
    for(unsigned i=0;i<4;++i) {
        reset(); deliver(controls[i],"N0CALL");
        assert(!aprs_s.nmsg && !queued);
        if (i%2==0) assert(aprs_s.out.active && aprs_s.out.acked && aprs_s.out.next_ms==1234);
        else assert(!aprs_s.out.active && !aprs_s.out.acked);
    }
    reset(); deliver("ack99","N0CALL"); assert(aprs_s.out.active && !aprs_s.out.acked);
    reset(); deliver("ack42","OTHER"); assert(aprs_s.out.active && !aprs_s.out.acked);
    reset(); deliver("rejoin at 5pm{42","OTHER"); assert(!aprs_s.nmsg && !queued);
    puts("positive controls: ack/rej state, mismatched ID and recipient routing passed");
    return 0;
}
