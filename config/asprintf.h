/* Shadow for upstream include/asprintf.h, windows-gnu targets only
   (build.zig puts config/ first there): zig's mingw stdio.h already
   declares asprintf/vasprintf, which collide with libsmb2's static
   shim. Empty body + upstream's include guard makes the shim a no-op. */
#ifndef _ASPRINTF_H_
#define _ASPRINTF_H_
#endif
