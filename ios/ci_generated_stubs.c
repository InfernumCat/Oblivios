/* CI-only placeholder tables. Real generated Oblivion code is private and
 * produced locally from the user's executable; this permits compile/link smoke
 * tests but is NOT a playable build. */
#include "rt_table.h"
#if !defined(GAME_OBLIVION)
#error "iOS CI generated-code stubs are only for Oblivion"
#endif
const FnEntry g_fn_table_exe[] = {{0, 0}};
const unsigned g_fn_count_exe = 0;
const FnEntry g_fn_table_d3dx9[] = {{0, 0}};
const unsigned g_fn_count_d3dx9 = 0;
const FnEntry g_fn_table_bink[] = {{0, 0}};
const unsigned g_fn_count_bink = 0;
