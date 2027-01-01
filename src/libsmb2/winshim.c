/* Windows-gnu-only shim (see build.zig): libsmb2's compat.h expects
   srandom/getlogin_r/writev/readv from the CRT or its own inline
   helpers, but zig's bundled mingw runtime lacks some of them. Bodies
   mirror compat.h's WSASend/WSARecv inline versions. */
#include <winsock2.h>
#include <ws2tcpip.h>
#include <bcrypt.h>
#include <limits.h>
#include <stdlib.h>
#include <errno.h>
#include <stddef.h>

struct iovec {
    unsigned long iov_len;
    void *iov_base;
};

int smbwebclient_winsock_init(void) {
    WSADATA data;
    int rc = WSAStartup(MAKEWORD(2, 2), &data);
    if (rc != 0) return rc;
    if (data.wVersion != MAKEWORD(2, 2)) {
        WSACleanup();
        return WSAVERNOTSUPPORTED;
    }
    return 0;
}

void smbwebclient_winsock_cleanup(void) {
    WSACleanup();
}

void smbwebclient_random_buf(void *buf, size_t len) {
    if (len == 0) return;
    if (len > ULONG_MAX || BCryptGenRandom(NULL, buf, (ULONG)len, BCRYPT_USE_SYSTEM_PREFERRED_RNG) != 0)
        abort();
}

void srandom(unsigned int seed) {
    (void)seed; /* libsmb2 seeds its fallback even when using a system RNG. */
}

int getlogin_r(char *buf, size_t size) {
    (void)buf;
    (void)size;
    return ENXIO;
}

int writev(SOCKET sock, struct iovec *iov, int nvecs) {
    DWORD ret;
    int res = WSASend(sock, (LPWSABUF)iov, nvecs, &ret, 0, NULL, NULL);
    if (res == 0) {
        return (int)ret;
    }
    return -1;
}

int readv(SOCKET sock, struct iovec *iov, int nvecs) {
    DWORD ret;
    DWORD flags = 0;
    int res = WSARecv(sock, (LPWSABUF)iov, nvecs, &ret, &flags, NULL, NULL);
    if (res == 0) {
        return (int)ret;
    }
    return -1;
}
