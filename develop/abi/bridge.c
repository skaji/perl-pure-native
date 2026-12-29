#include <stdint.h>
#include "bridge.h"

/* Experimental only. The Perl wrapper must restore the mark on sub exit. */
#ifdef MULTI
struct interpreter;
#define CTX struct interpreter *interp,
#define ARG interp,
#else
#define CTX
#define ARG
#endif

typedef struct sv SV;
typedef struct cv CV;
extern SV *Perl_get_sv(CTX const char *, int);
extern char *Perl_sv_pvn_force_flags(CTX SV *, size_t *, unsigned);

__attribute__((visibility("default")))
void ENTRY(CTX CV *cv)
{
    (void)cv;
    SV *frame = Perl_get_sv(ARG "Experiment::frame", 0);
    if (!frame) return;
    size_t size;
    unsigned char *p = (unsigned char *)Perl_sv_pvn_force_flags(ARG frame, &size, 0);
    if (!p || size < sizeof(size_t)) return;
    size_t len;
    __builtin_memcpy(&len, p, sizeof len);
    size_t available = size - sizeof len;
    if (len > available) return;
    unsigned char *input = p + sizeof len;
    size_t n = transform(input, len, input + len, available - len);
    __builtin_memcpy(p, &n, sizeof n);
}
