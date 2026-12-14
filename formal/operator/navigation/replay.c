// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
// Appended to the existing operator fixture in a temporary archived source tree.
static void navigation_draft(void)
{
 draw();
 CHECK(screen.depth == 3 && !strcmp(screen.screen,"group"));
 CHECK(strstr(rendered,"<50%>") != NULL);
 CHECK(ui_svc_setting_get(UI_SET_BRIGHTNESS) == 100);
 CHECK(ui_app_brightness() == 100);
}
int main(int argc, char **argv)
{
 if (argc != 3) return 2;
 bool compact = atoi(argv[1]), confirm = atoi(argv[2]);
 prepare(compact, false);
 setting(UI_SET_AUTO_LOCK_S, 30);
 button(K_GREEN,80); button(K_0+7,80); button(K_0+2,80);
 button(K_GREEN,80); button(K_0+5,80); button(K_0,80);
 navigation_draft();
 CHECK(!screen.locked);
 wait_ms(31000);
 navigation_draft();
 CHECK(screen.locked);
 button(K_0+9,80); button(K_RED,800);
 navigation_draft();
 CHECK(screen.locked);
 button(K_STAR,800);
 navigation_draft();
 CHECK(!screen.locked);
 if (confirm) button(K_GREEN,80);
 button(K_RED,800);
 CHECK(screen.depth == 0 && !strcmp(screen.screen,"home"));
 CHECK(ui_svc_setting_get(UI_SET_BRIGHTNESS) == (confirm ? 50 : 100));
 CHECK(ui_app_brightness() == (confirm ? 50 : 100));
 printf("navigation layout=%s finish=%s checks=%d failures=%d\n",
        compact ? "128x64" : "160x120", confirm ? "confirm" : "escape", checks, failures);
 return failures != 0;
}
