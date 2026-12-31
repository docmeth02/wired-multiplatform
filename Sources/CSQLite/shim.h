/* SQLite of the system, which the Mac has as a module of its own. */

#ifdef _WIN32
#include <windows.h>
#include <winsqlite/winsqlite3.h>
#else
#include <sqlite3.h>
#endif
