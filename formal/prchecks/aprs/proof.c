// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
#include <assert.h>
#include <string.h>
#include "aprs/aprs_fmt.h"
#include "parser.inc"

extern unsigned nondet_uint(void);
extern unsigned char nondet_byte(void);
static int whitespace(char c) { return c == ' ' || c == '\r' || c == '\n'; }
int main(void)
{
    unsigned len = nondet_uint();
    __CPROVER_assume(len <= 16);
    char wire[27] = ":N0CALL   :";
    for (unsigned i = 0; i < 16; ++i) wire[11+i] = nondet_byte();
    const char *body = wire + 11;
    aprs_parsed_t p = {0};
    parse_message(wire, len + 11, &p);
    // Independent grammar: prefix, 1..5 nonseparator bytes, end/whitespace/reply-ack.
    unsigned number = 0;
    int pref = len >= 3 && (!memcmp(body,"ack",3) || !memcmp(body,"rej",3));
    if (pref) {
        for (unsigned i = 3; i < len; ++i) {
            if (body[i] == '{' || body[i] == '}' || whitespace(body[i])) break;
            ++number;
        }
    }
    int suffix = 0;
    if (pref && number >= 1 && number <= 5) {
        unsigned tail = 3 + number;
        suffix = tail < len && body[tail] == '}';
        int only_space = 1;
        for (unsigned i = tail; i < len; ++i) if (!whitespace(body[i])) only_space = 0;
        suffix |= only_space;
    }
    int control = pref && number >= 1 && number <= 5 && suffix;
    assert((p.ack || p.rej) == control);
    assert(!(p.ack && p.rej));
    if (control) {
        assert(p.ack == (body[0] == 'a'));
        assert(p.text_len == 0);
        assert(p.msgno[number] == 0);
        assert(!memcmp(p.msgno, body+3, number));
    } else {
        unsigned textlen = len;
        for (unsigned i = 0; i < len; ++i) if (body[i] == '{') textlen = i;
        assert(p.text_len == textlen);
        assert(p.text == body);
        if (textlen == len) assert(p.msgno[0] == 0);
    }
    assert(!strcmp(p.addressee, "N0CALL"));
    return 0;
}
