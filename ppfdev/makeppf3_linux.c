/*
 *     MakePPF3.c (Linux Version)
 *     written by Icarus/Paradox
 *
 *     Big Endian support by Hu Kares.
 *
 *     Creates PPF3.0 Patches.
 *     Feel free to use this source in and for your own
 *     programms.
 *
 *     To compile enter:
 *     gcc -D_LARGEFILE_SOURCE -D_FILE_OFFSET_BITS=64 -D_LARGEFILE64_SOURCE makeppf3_linux.c
 *
 */

#include "ppf3.h"
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>

static int writeChanges(FILE *patch, const unsigned char *old, const unsigned char *newData,
                        size_t size, uint64_t base) {
    size_t i = 0;
    while (i < size) {
        if (old[i] == newData[i]) { i++; continue; }
        size_t start = i;
        while (i < size && i - start < 255 && old[i] != newData[i]) i++;
        uint64_t offset = base + start;
        unsigned char record[9];
        for (size_t j = 0; j < 8; j++) record[j] = offset >> (8 * j);
        record[8] = (unsigned char)(i - start);
        if (fwrite(record, 1, sizeof(record), patch) != sizeof(record) ||
            fwrite(newData + start, 1, i - start, patch) != i - start) return PPFERROR_FAILED_TO_CREATE;
    }
    return 0;
}

int makePPF(const char *original, const char *modified, const char *output) {
    FILE *old = fopen(original, "rb"), *newData = fopen(modified, "rb"), *patch = NULL;
    unsigned char *buffers = NULL;
    const size_t block = 1024 * 1024;
    struct stat a, b;
    int result = PPFERROR_FAILED_TO_OPEN;
    if (!old || !newData || fstat(fileno(old), &a) || fstat(fileno(newData), &b)) goto done;
    result = PPFERROR_WRONG_INPUT_SIZE;
    if (a.st_size <= 0 || a.st_size != b.st_size) goto done;
    result = PPFERROR_OUT_OF_MEMORY;
    buffers = malloc(2 * block);
    if (!buffers) goto done;
    result = PPFERROR_FAILED_TO_CREATE;
    patch = fopen(output, "wb");
    if (!patch) goto done;
    unsigned char header[60] = "PPF30";
    header[5] = 2;
    memset(header + 6, ' ', 50);
    header[57] = a.st_size >= 0x9320 + 1024;
    if (fwrite(header, 1, sizeof(header), patch) != sizeof(header)) goto done;
    if (header[57] && (fseeko(old, 0x9320, SEEK_SET) || fread(buffers, 1, 1024, old) != 1024 ||
                       fwrite(buffers, 1, 1024, patch) != 1024 || fseeko(old, 0, SEEK_SET))) goto done;
    for (off_t pos = 0; pos < a.st_size;) {
        size_t n = a.st_size - pos < (off_t)block ? (size_t)(a.st_size - pos) : block;
        if (fread(buffers, 1, n, old) != n || fread(buffers + block, 1, n, newData) != n ||
            writeChanges(patch, buffers, buffers + block, n, pos)) goto done;
        pos += n;
    }
    result = 0;
done:
    if (patch && fclose(patch)) result = PPFERROR_FAILED_TO_CREATE;
    if (old) fclose(old);
    if (newData) fclose(newData);
    free(buffers);
    return result;
}
