/* Minimal config.h for the Zig spike build of libsmb2 7.0.0.
   Adapted from upstream cmake/config.h.cmake + include/apple/config.h:
   POSIX feature set, no Kerberos/GSSAPI, no OpenSSL, no QUIC/RDMA. */
#ifndef SMB_SPIKE_CONFIG_H
#define SMB_SPIKE_CONFIG_H

#ifndef _U_
#define _U_ __attribute__((unused))
#endif

#define PACKAGE "libsmb2"
#define PACKAGE_NAME "libsmb2"
#define PACKAGE_STRING "libsmb2 7.0.0"
#define PACKAGE_TARNAME "libsmb2"
#define PACKAGE_VERSION "7.0.0"
#define VERSION "7.0.0"
#define STDC_HEADERS 1

#if defined(_WIN32) || defined(_WINDOWS)
#include <stddef.h>
void smbwebclient_random_buf(void *buf, size_t len);
#define arc4random_buf smbwebclient_random_buf
#define HAVE_ARC4RANDOM_BUF 1
#define HAVE_STDINT_H 1
#define HAVE_FCNTL_H 1
#define HAVE_LINGER 1
#define HAVE_TIME_H 1
#define HAVE_STRUCT_ADDRINFO 1
#define HAVE_STRUCT_IOVEC 1
#define HAVE_SOCKADDR_STORAGE 1
#else
#define HAVE_ARPA_INET_H 1
#define HAVE_DLFCN_H 1
#define HAVE_ERRNO_H 1
#define HAVE_FCNTL_H 1
#define HAVE_INTTYPES_H 1
#define HAVE_LINGER 1
#define HAVE_NETDB_H 1
#define HAVE_NETINET_IN_H 1
#define HAVE_NETINET_TCP_H 1
#define HAVE_POLL_H 1
#define HAVE_SOCKADDR_STORAGE 1
#define HAVE_STDINT_H 1
#define HAVE_STDIO_H 1
#define HAVE_STDLIB_H 1
#define HAVE_STRING_H 1
#define HAVE_STRINGS_H 1
#define HAVE_STRUCT_ADDRINFO 1
#define HAVE_STRUCT_IOVEC 1
#define HAVE_SYS_ERRNO_H 1
#define HAVE_SYS_FCNTL_H 1
#define HAVE_SYS_IOCTL_H 1
#define HAVE_SYS_POLL_H 1
#define HAVE_SYS_SOCKET_H 1
#define HAVE_SYS_STAT_H 1
#define HAVE_SYS_TIME_H 1
#define HAVE_SYS_TYPES_H 1
#define HAVE_SYS_UIO_H 1
#define HAVE_TIME_H 1
#define HAVE_UNISTD_H 1
#if defined(__APPLE__) || defined(__OpenBSD__) || defined(__FreeBSD__) || defined(__NetBSD__) || defined(__DragonFly__)
#define HAVE_SOCKADDR_LEN 1
#define HAVE_ARC4RANDOM_BUF 1
#endif
#if defined(__linux__) && !defined(__ANDROID__)
#define HAVE_SYS_RANDOM_H 1
#define HAVE_GETRANDOM 1
#define HAVE_DEV_URANDOM 1
#endif
#endif

#endif /* SMB_SPIKE_CONFIG_H */
