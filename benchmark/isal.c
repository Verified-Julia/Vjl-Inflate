// Copyright (c) 2026 Kamila Szewczyk
// SPDX-License-Identifier: AGPL-3.0-only

#include <stddef.h>
#include <stdint.h>
#include "igzip_lib.h"

int isal_raw_inflate(const uint8_t *in, size_t inlen, uint8_t *out, size_t outlen, size_t *actual) {
    struct inflate_state st;
    isal_inflate_init(&st);
    st.next_in = (uint8_t *)in;
    st.avail_in = (uint32_t)inlen;
    st.next_out = out;
    st.avail_out = (uint32_t)outlen;
    st.crc_flag = ISAL_DEFLATE;
    int r = isal_inflate_stateless(&st);
    *actual = st.total_out;
    return r;
}
