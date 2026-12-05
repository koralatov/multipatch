/*-
 * Copyright 2003-2005 Colin Percival
 * All rights reserved
 *
 * Redistribution and use in source and binary forms, with or without
 * modification, are permitted providing that the following conditions 
 * are met:
 * 1. Redistributions of source code must retain the above copyright
 *    notice, this list of conditions and the following disclaimer.
 * 2. Redistributions in binary form must reproduce the above copyright
 *    notice, this list of conditions and the following disclaimer in the
 *    documentation and/or other materials provided with the distribution.
 *
 * THIS SOFTWARE IS PROVIDED BY THE AUTHOR ``AS IS'' AND ANY EXPRESS OR
 * IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED
 * WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
 * ARE DISCLAIMED.  IN NO EVENT SHALL THE AUTHOR BE LIABLE FOR ANY
 * DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
 * DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS
 * OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION)
 * HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT,
 * STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING
 * IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE
 * POSSIBILITY OF SUCH DAMAGE.
 */

#if 0
__FBSDID("$FreeBSD: src/usr.bin/bsdiff/bspatch/bspatch.c,v 1.1 2005/08/06 01:59:06 cperciva Exp $");
#endif

#include <bzlib.h>
#include <stdlib.h>
#include <stdio.h>
#include <string.h>
#include <err.h>
#include <unistd.h>
#include <fcntl.h>

static off_t offtin(unsigned char *buf)
{
	off_t y;

	y=buf[7]&0x7F;
	y=y*256;y+=buf[6];
	y=y*256;y+=buf[5];
	y=y*256;y+=buf[4];
	y=y*256;y+=buf[3];
	y=y*256;y+=buf[2];
	y=y*256;y+=buf[1];
	y=y*256;y+=buf[0];

	if(buf[7]&0x80) y=-y;

	return y;
}

#include <stdint.h>
#include <sys/stat.h>

struct reader {
    FILE *file;
    BZFILE *stream;
};

static int openReader(struct reader *r, const char *path, off_t offset) {
    int error;
    r->file = fopen(path, "rb");
    if (!r->file || fseeko(r->file, offset, SEEK_SET)) return 0;
    r->stream = BZ2_bzReadOpen(&error, r->file, 0, 0, NULL, 0);
    return r->stream && error == BZ_OK;
}

static int readExact(struct reader *r, unsigned char *data, int count) {
    int error;
    int n = BZ2_bzRead(&error, r->stream, data, count);
    return n == count && (error == BZ_OK || error == BZ_STREAM_END);
}

int bspatch_perform(const char *oldfile, const char *newfile, const char *patchfile) {
    struct reader readers[3] = {0};
    FILE *headerFile = fopen(patchfile, "rb"), *old = NULL, *output = NULL;
    unsigned char header[32], data[65536], source[65536];
    struct stat patchInfo, oldInfo;
    int result = 1;
    if (!headerFile || fstat(fileno(headerFile), &patchInfo)) goto done;
    result = 2;
    if (fread(header, 1, 32, headerFile) != 32 || memcmp(header, "BSDIFF40", 8)) goto done;
    off_t control = offtin(header + 8), diff = offtin(header + 16), remaining = offtin(header + 24);
    if (control < 0 || diff < 0 || remaining < 0 || control > patchInfo.st_size - 32 ||
        diff > patchInfo.st_size - 32 - control) goto done;
    result = 1;
    if (!openReader(&readers[0], patchfile, 32) || !openReader(&readers[1], patchfile, 32 + control) ||
        !openReader(&readers[2], patchfile, 32 + control + diff)) goto done;
    old = fopen(oldfile, "rb");
    if (!old || fstat(fileno(old), &oldInfo)) goto done;
    output = fopen(newfile, "wb");
    if (!output) goto done;
    off_t pos = 0;
    while (remaining > 0) {
        off_t ctrl[3];
        result = 2;
        for (int i = 0; i < 3; i++) {
            if (!readExact(&readers[0], header, 8)) goto done;
            ctrl[i] = offtin(header);
        }
        if (ctrl[0] < 0 || ctrl[1] < 0 || ctrl[0] > remaining || ctrl[1] > remaining - ctrl[0]) goto done;
        for (int part = 0; part < 2; part++) {
            for (off_t left = ctrl[part]; left > 0;) {
                int n = left < (off_t)sizeof(data) ? (int)left : (int)sizeof(data);
                if (!readExact(&readers[part + 1], data, n)) goto done;
                if (part == 0) {
                    off_t next;
                    if (__builtin_add_overflow(pos, n, &next)) goto done;
                    // BSDIFF treats source bytes outside the file as zero.
                    off_t first = pos < 0 ? 0 : pos;
                    off_t end = next < oldInfo.st_size ? next : oldInfo.st_size;
                    if (first < end) {
                        size_t size = (size_t)(end - first);
                        if (fseeko(old, first, SEEK_SET) || fread(source, 1, size, old) != size) {
                            result = 1;
                            goto done;
                        }
                        for (size_t i = 0; i < size; i++) data[(size_t)(first - pos) + i] += source[i];
                    }
                    pos = next;
                }
                if (fwrite(data, 1, n, output) != (size_t)n) { result = 1; goto done; }
                remaining -= n;
                left -= n;
            }
        }
        if (__builtin_add_overflow(pos, ctrl[2], &pos)) goto done;
    }
    result = 0;
done:
    for (int i = 0; i < 3; i++) {
        int error;
        if (readers[i].stream) BZ2_bzReadClose(&error, readers[i].stream);
        if (readers[i].file) fclose(readers[i].file);
    }
    if (headerFile) fclose(headerFile);
    if (old) fclose(old);
    if (output && fclose(output)) result = 1;
    return result;
}
