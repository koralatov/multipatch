//
//  librup.c
//  Created by Paul Kratt on 12/1/18.
//
//  Based on the original PHP implementation of Ninja2 written by Derrick Sobodash in 2006.

#include "librup.h"
#include <string.h>
#include <stdbool.h>
#include <stdlib.h>
#include <unistd.h>
#include "md5.h"

#include <stdint.h>
#include <limits.h>
#include <sys/stat.h>

static const unsigned char chart_20mbit[] = {
                              1,   3,   5,   7,   9,  11,  13,  15,  17,  19,  21,  23,  25,  27,  29,
                              31,  33,  35,  37,  39,  41,  43,  45,  47,  49,  51,  53,  55,  57,  59,
                              61,  63,  65,  67,  69,  71,  73,  75,  77,  79,  64,  66,  68,  70,  72,
                              74,  76,  78,  32,  34,  36,  38,  40,  42,  44,  46,  48,  50,  52,  54,
                              56,  58,  60,  62,   0,   2,   4,   6,   8,  10,  12,  14,  16,  18,  20,
                              22,  24,  26,  28,  30
        };
static const unsigned char chart_24mbit[] = {
                              1,   3,   5,   7,   9,  11,  13,  15,  17,  19,  21,  23,  25,  27,  29,
                              31,  33,  35,  37,  39,  41,  43,  45,  47,  49,  51,  53,  55,  57,  59,
                              61,  63,  65,  67,  69,  71,  73,  75,  77,  79,  81,  83,  85,  87,  89,
                              91,  93,  95,  64,  66,  68,  70,  72,  74,  76,  78,  80,  82,  84,  86,
                              88,  90,  92,  94,   0,   2,   4,   6,   8,  10,  12,  14,  16,  18,  20,
                              22,  24,  26,  28,  30,  32,  34,  36,  38,  40,  42,  44,  46,  48,  50,
                              52,  54,  56,  58,  60,  62
        };
static const unsigned char chart_48mbit[] = {
                              129, 131, 133, 135, 137, 139, 141, 143, 145, 147, 149, 151, 153, 155, 157,
                              159, 161, 163, 165, 167, 169, 171, 173, 175, 177, 179, 181, 183, 185, 187,
                              189, 191, 128, 130, 132, 134, 136, 138, 140, 142, 144, 146, 148, 150, 152,
                              154, 156, 158, 160, 162, 164, 166, 168, 170, 172, 174, 176, 178, 180, 182,
                              184, 186, 188, 190,   1,   3,   5,   7,   9,  11,  13,  15,  17,  19,  21,
                              23,  25,  27,  29,  31,  33,  35,  37,  39,  41,  43,  45,  47,  49,  51,
                              53,  55,  57,  59,  61,  63,  65,  67,  69,  71,  73,  75,  77,  79,  81,
                              83,  85,  87,  89,  91,  93,  95,  97,  99, 101, 103, 105, 107, 109, 111,
                              113, 115, 117, 119, 121, 123, 125, 127,   0,   2,   4,   6,   8,  10,  12,
                              14,  16,  18,  20,  22,  24,  26,  28,  30,  32,  34,  36,  38,  40,  42,
                              44,  46,  48,  50,  52,  54,  56,  58,  60,  62,  64,  66,  68,  70,  72,
                              74,  76,  78,  80,  82,  84,  86,  88,  90,  92,  94,  96,  98, 100, 102,
                              104, 106, 108, 110, 112, 114, 116, 118, 120, 122, 124, 126
        };

typedef struct {
    unsigned char *data;
    size_t size;
} Bytes;

static bool readFile(FILE *file, Bytes *out) {
    struct stat s;
    if (fstat(fileno(file), &s) || s.st_size < 0 || (uintmax_t)s.st_size > SIZE_MAX) return false;
    out->size = (size_t)s.st_size;
    out->data = malloc(out->size ? out->size : 1);
    return out->data && fread(out->data, 1, out->size, file) == out->size;
}

static bool number(FILE *file, size_t *value) {
    int width = fgetc(file);
    if (width < 0 || width > (int)sizeof(size_t)) return false;
    *value = 0;
    for (int i = 0; i < width; i++) {
        int byte = fgetc(file);
        if (byte == EOF) return false;
        *value |= (size_t)byte << (8 * i);
    }
    return true;
}

static bool signature(Bytes bytes, size_t offset, const char *sig, size_t n) {
    return offset <= bytes.size && n <= bytes.size - offset && !memcmp(bytes.data + offset, sig, n);
}

// UNIF stores program and character data in separate banks. Preserve all other chunks.
static bool unifBanks(Bytes image, Bytes *rom, bool restore) {
    if (image.size < 32) return false;
    size_t at = 32, used = 0;
    while (at < image.size) {
        if (image.size - at < 8) return false;
        unsigned char *tag = image.data + at;
        uint32_t length = 0;
        for (int i = 0; i < 4; i++) length |= (uint32_t)tag[4+i] << (8*i);
        at += 8;
        if (length > image.size - at) return false;
        if ((!memcmp(tag, "PRG", 3) || !memcmp(tag, "CHR", 3)) &&
            ((tag[3] >= '0' && tag[3] <= '9') || (tag[3] >= 'A' && tag[3] <= 'F'))) {
            if (length > rom->size - used) return false;
            if (restore) memcpy(image.data + at, rom->data + used, length);
            else memcpy(rom->data + used, image.data + at, length);
            used += length;
        }
        at += length;
    }
    if (restore) return used == rom->size;
    rom->size = used;
    return true;
}

static bool normalise(Bytes image, int type, Bytes *rom, size_t *header, bool *unif) {
    size_t skip = 0;
    bool snes = type == 3, smd = false;
    if (type == 1) {
        if (signature(image, 0, "NES", 3)) *header = skip = 16;
        else if (signature(image, 8, "\xAA\xBB", 2)) *header = skip = 512;
        else *unif = signature(image, 0, "UNIF", 4);
    } else if (snes && image.size % 32768) {
        skip = 512;
        if (signature(image, 0x1e8, "NSRT", 4)) *header = skip;
    } else if ((type == 5 && image.size % 0x4000) || (type == 8 && image.size % 0x1000)) skip = 512;
    else if (type == 9 && signature(image, 0, "LYNX", 4)) *header = skip = 64;
    else if ((type == 6 || type == 7) && !signature(image, type == 6 ? 0x7ff4 : 0x100, "SEGA", 4) &&
             signature(image, 8, "\xAA\xBB", 2)) { smd = true; skip = 512; }
    if (skip > image.size) return false;
    rom->size = image.size - skip;
    rom->data = malloc(rom->size ? rom->size : 1);
    if (!rom->data) return false;
    unsigned char *src = image.data + skip;
    memcpy(rom->data, src, rom->size);
    if (*unif) return unifBanks(image, rom, false);
    if (type == 4 && signature(image, 0, "\x37\x80\x40\x12", 4)) {
        if (rom->size % 2) return false;
        for (size_t i = 0; i < rom->size; i += 2) { rom->data[i] = src[i+1]; rom->data[i+1] = src[i]; }
    }
    if (smd) {
        for (size_t at = 0; rom->size - at >= 16384; at += 16384)
            for (size_t i = 0; i < 8192; i++) {
                rom->data[at+2*i] = src[at+i];
                rom->data[at+2*i+1] = src[at+8192+i];
            }
    }
    if (snes && rom->size >= 32768 && rom->size % 32768 == 0) {
        unsigned sum = (src[0x7fdc] | src[0x7fdd]<<8) + (src[0x7fde] | src[0x7fdf]<<8);
        if (sum == 65535 && (src[0x7fd5] & 1)) {
            size_t blocks = rom->size / 32768;
            const unsigned char *map = NULL;
            if (!signature(image, 8, "SUPERUFO", 8)) {
                if (blocks == sizeof(chart_20mbit)) map = chart_20mbit;
                if (blocks == sizeof(chart_24mbit)) map = chart_24mbit;
                if (blocks == sizeof(chart_48mbit)) map = chart_48mbit;
            }
            if (!map && blocks % 2) return false;
            for (size_t i = 0; i < blocks; i++) {
                size_t dest = map ? map[i] : (i < blocks/2 ? 2*i+1 : 2*(i-blocks/2));
                if (dest >= blocks) return false;
                memcpy(rom->data + dest*32768, src + i*32768, 32768);
            }
        }
    }
    return true;
}

static bool matches(Bytes data, const unsigned char expected[16]) {
    MD5_CTX ctx;
    unsigned char digest[16];
    MD5_Init(&ctx);
    MD5_Update(&ctx, data.data, data.size);
    MD5_Final(digest, &ctx);
    return !memcmp(digest, expected, 16);
}

int rup2_apply(const char *patchPath, const char *targetPath) {
    FILE *patch = fopen(patchPath, "rb"), *target = fopen(targetPath, "r+b");
    Bytes image = {0}, rom = {0};
    unsigned char magic[6], hashes[2][16];
    size_t sizes[2], header = 0;
    bool unif = false;
    int result = RUP_UNREADABLE_FILE;
    if (!patch || !target || !readFile(target, &image)) goto done;
    result = RUP_WRONG_FORMAT;
    if (fread(magic, 1, 6, patch) != 6 || memcmp(magic, "NINJA2", 6)) goto done;
    result = RUP_BAD_PATCH;
    if (fseeko(patch, 2048, SEEK_SET) || fgetc(patch) != 1) goto done;
    // The app accepts one selected file. Never resolve a filename from the patch.
    int nameLength = fgetc(patch);
    if (nameLength < 0 || fseeko(patch, nameLength, SEEK_CUR)) goto done;
    int type = fgetc(patch);
    if (type < 0 || !number(patch, &sizes[0]) || !number(patch, &sizes[1]) ||
        fread(hashes, 1, 32, patch) != 32 || !normalise(image, type, &rom, &header, &unif)) goto done;
    int side;
    if (rom.size == sizes[0] && matches(rom, hashes[0])) side = 0;
    else if (rom.size == sizes[1] && matches(rom, hashes[1])) side = 1;
    else { result = RUP_MD5_MISMATCH; goto done; }
    size_t outputSize = sizes[1-side], common = rom.size < outputSize ? rom.size : outputSize;
    bool gotTail = false;
    for (;;) {
        int command = fgetc(patch);
        if (!command) break;
        size_t length, offset;
        if (command == 2) {
            if (!number(patch, &offset) || !number(patch, &length) || offset > common || length > common-offset)
                goto done;
            for (size_t i = 0; i < length; i++) {
                int byte = fgetc(patch);
                if (byte == EOF) goto done;
                rom.data[offset+i] ^= byte;
            }
        } else if (command == 'A' || command == 'M') {
            size_t difference = sizes[0] > sizes[1] ? sizes[0]-sizes[1] : sizes[1]-sizes[0];
            if (gotTail || !number(patch, &length) || length != difference) goto done;
            struct stat info;
            off_t at = ftello(patch);
            if (at < 0 || fstat(fileno(patch), &info) || at > info.st_size || length > (uint64_t)(info.st_size-at)) goto done;
            if (outputSize > rom.size) {
                unsigned char *larger = realloc(rom.data, outputSize);
                if (!larger) goto done;
                rom.data = larger;
                if (fread(larger+common, 1, length, patch) != length) goto done;
                for (size_t i = common; i < outputSize; i++) larger[i] ^= 0xff;
            } else if (fseeko(patch, length, SEEK_CUR)) goto done;
            gotTail = true;
        } else goto done;
    }
    if (sizes[0] != sizes[1] && !gotTail) goto done;
    rom.size = outputSize;
    if (!matches(rom, hashes[1-side])) { result = RUP_MD5_MISMATCH; goto done; }
    if (unif && !unifBanks(image, &rom, true)) goto done;
    result = RUP_UNREADABLE_FILE;
    if (fseeko(target, 0, SEEK_SET)) goto done;
    Bytes body = unif ? image : rom;
    if (fwrite(image.data, 1, header, target) != header ||
        fwrite(body.data, 1, body.size, target) != body.size ||
        fflush(target) || ftruncate(fileno(target), ftello(target))) goto done;
    result = 0;
done:
    if (target && fclose(target)) result = RUP_UNREADABLE_FILE;
    if (patch) fclose(patch);
    free(rom.data);
    free(image.data);
    return result;
}
