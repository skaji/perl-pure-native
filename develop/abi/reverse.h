#ifndef PPN_REVERSE_H
#define PPN_REVERSE_H

#include <stddef.h>

/* Return the number of result bytes or SIZE_MAX on failure.
 * The operation must respect the output capacity. */
size_t reverse(const unsigned char *in, size_t len, unsigned char *out, size_t capacity);

#endif
