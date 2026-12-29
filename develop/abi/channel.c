#include "bridge.h"
#include <errno.h>
#include <fcntl.h>
#include <pthread.h>
#include <stdint.h>
#include <sys/socket.h>
#include <unistd.h>

/* Single client, one load per process. Never unload while the thread runs. */
enum { CAP = 16385 };
int service_fd = -1;
static int peer;

static int transfer(int sending, void *buf, size_t len)
{
    unsigned char *p = buf;
    while (len) {
        ssize_t n = sending ? send(peer, p, len, MSG_NOSIGNAL)
                            : recv(peer, p, len, 0);
        if (n < 0 && errno == EINTR) continue;
        if (n <= 0) return 0;
        p += n;
        len -= n;
    }
    return 1;
}

static int dispatch(void)
{
    unsigned char in[CAP], out[CAP];
    uint32_t len;
    if (!transfer(0, &len, sizeof len) || len > CAP || !transfer(0, in, len)) return 0;
    size_t n = transform(in, len, out, CAP);
    len = n > CAP ? UINT32_MAX : (uint32_t)n;
    return transfer(1, &len, sizeof len) && (n > CAP || transfer(1, out, n));
}

#ifdef SYNCHRONOUS
/* These still have XSUB signatures. The Perl sub restores the mark. */
struct interpreter;
struct cv;
void tick_single(struct cv *cv)
{
    (void)cv;
    dispatch();
}
void tick_multi(struct interpreter *interp, struct cv *cv)
{
    (void)interp;
    tick_single(cv);
}
#else
static void *worker(void *arg)
{
    (void)arg;
    while (dispatch()) {}
    close(peer);
    return NULL;
}
#endif

__attribute__((constructor)) static void launch(void)
{
    int pair[2];
    if (socketpair(AF_UNIX, SOCK_STREAM, 0, pair)) return;
    peer = pair[1];
    if (fcntl(pair[0], F_SETFD, FD_CLOEXEC) || fcntl(peer, F_SETFD, FD_CLOEXEC))
        goto fail;
#ifdef SYNCHRONOUS
    /* Both messages must fit before the receiver runs. Fail instead of hanging. */
    int size = 131072;
    for (int i = 0; i < 2; i++) {
        if (setsockopt(pair[i], SOL_SOCKET, SO_SNDBUF, &size, sizeof size) ||
            setsockopt(pair[i], SOL_SOCKET, SO_RCVBUF, &size, sizeof size) ||
            fcntl(pair[i], F_SETFL, O_NONBLOCK)) goto fail;
    }
#else
    pthread_t thread;
    if (pthread_create(&thread, NULL, worker, NULL)) goto fail;
    pthread_detach(thread);
#endif
    service_fd = pair[0];
    return;
fail:
    close(pair[0]);
    close(peer);
}
