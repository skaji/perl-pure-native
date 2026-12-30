#include <stddef.h>
#include <stdint.h>

size_t identity(const unsigned char *in, size_t len, unsigned char *out, size_t capacity)
{
    if (len > capacity) return SIZE_MAX;
    for (size_t i = 0; i < len; i++) out[i] = in[i];
    return len;
}

size_t concat(const unsigned char *a, size_t alen,
              const unsigned char *b, size_t blen,
              unsigned char *out, size_t capacity)
{
    if (alen > capacity || blen > capacity - alen) return SIZE_MAX;
    for (size_t i = 0; i < alen; i++) out[i] = a[i];
    for (size_t i = 0; i < blen; i++) out[alen + i] = b[i];
    return alen + blen;
}
