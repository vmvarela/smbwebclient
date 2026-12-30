/* Pre-included only for Windows targets (see build.zig): zig's windows.h
   errors when winsock2.h is included after it, and libsmb2's compat.h
   includes windows.h first. */
#include <winsock2.h>
