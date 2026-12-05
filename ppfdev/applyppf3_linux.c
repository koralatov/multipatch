/*
 *     ApplyPPF3.c (Linux Version)
 *     written by Icarus/Paradox
 *
 *     Big Endian support by Hu Kares.
 *
 *     Applies PPF1.0, PPF2.0 & PPF3.0 Patches (including PPF3.0 Undo support)
 *     Feel free to use this source in and for your own
 *     programms.
 *
 *     To compile enter:
 *     gcc -D_LARGEFILE_SOURCE -D_FILE_OFFSET_BITS=64 -D_LARGEFILE64_SOURCE applyppf3_linux.c
 *
 */

#include "ppf3.h"
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <sys/stat.h>

static uint64_t littleEndian(const unsigned char *data, size_t width) {
    uint64_t value = 0;
    while (width) value = (value << 8) | data[--width];
    return value;
}

static int apply(FILE *patch, FILE *image) {
    struct stat p, b;
    unsigned char header[60], data[1024], expected[1024];
    if (fstat(fileno(patch), &p) || fstat(fileno(image), &b) ||
        fread(header, 1, 56, patch) != 56) return PPFERROR_PATCH_VALIDATION_FAILED;
    int version = header[3] - '0';
    if (memcmp(header, "PPF", 3) || version < 1 || version > 3 || header[4] != '0')
        return PPFERROR_VERSION_UNSUPPORTED;
    if (version >= 2 && fread(header + 56, 1, 4, patch) != 4) return PPFERROR_PATCH_VALIDATION_FAILED;
    if (version == 2 && littleEndian(header + 56, 4) != (uint64_t)b.st_size) return PPFERROR_WRONG_INPUT_SIZE;
    if (version == 2 || (version == 3 && header[57])) {
        off_t pos = version == 3 && header[56] ? 0x80a0 : 0x9320;
        if (fseeko(image, pos, SEEK_SET) || fread(data, 1, 1024, image) != 1024 ||
            fread(expected, 1, 1024, patch) != 1024 || memcmp(data, expected, 1024))
            return PPFERROR_PATCH_VALIDATION_FAILED;
    }
    off_t start = ftello(patch), end = p.st_size;
    if (start < 0) return PPFERROR_PATCH_VALIDATION_FAILED;
    if (version >= 2) {
        size_t width = version == 2 ? 4 : 2;
        if (end - start >= (off_t)(16 + width)) {
            if (fseeko(patch, end - 16 - width, SEEK_SET) || fread(data, 1, 16 + width, patch) != 16 + width)
                return PPFERROR_PATCH_VALIDATION_FAILED;
            if (!memcmp(data, "@END_FILE_ID.DIZ", 16)) {
                off_t length = littleEndian(data + 16, width) + 34 + width;
                if (length > end - start || fseeko(patch, end - length, SEEK_SET) ||
                    fread(data, 1, 18, patch) != 18 || memcmp(data, "@BEGIN_FILE_ID.DIZ", 18))
                    return PPFERROR_PATCH_VALIDATION_FAILED;
                end -= length;
            }
        }
        if (fseeko(patch, start, SEEK_SET)) return PPFERROR_PATCH_VALIDATION_FAILED;
    }
    size_t width = version == 3 ? 8 : 4;
    int undo = version == 3 && header[58];
    off_t left = end - start;
    while (left > 0) {
        if (left < (off_t)(width + 1) || fread(data, 1, width + 1, patch) != width + 1)
            return PPFERROR_PATCH_VALIDATION_FAILED;
        uint64_t offset = littleEndian(data, width);
        size_t n = data[width], payload = undo ? 2 * n : n;
        left -= width + 1;
        if (left < (off_t)payload || offset > INT64_MAX - n ||
            fread(data, 1, payload, patch) != payload || fseeko(image, (off_t)offset, SEEK_SET) ||
            fwrite(data, 1, n, image) != n) return PPFERROR_PATCH_VALIDATION_FAILED;
        left -= payload;
    }
    return 0;
}

int applyPPF(const char *binFile, const char *patchFile) {
    FILE *image = fopen(binFile, "r+b"), *patch = fopen(patchFile, "rb");
    int result = image && patch ? apply(patch, image) : PPFERROR_FAILED_TO_OPEN;
    if (patch) fclose(patch);
    if (image && fclose(image)) result = PPFERROR_FAILED_TO_CREATE;
    return result;
}
