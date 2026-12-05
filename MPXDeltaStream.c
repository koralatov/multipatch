#include "MPXDeltaStream.h"
#include "xdelta3.h"
#include <sys/stat.h>

// Keep I/O bounded while letting the encoder find distant matching blocks.
static const usize_t blockSize = 256 * 1024;
static const xoff_t searchWindow = 8 * 1024 * 1024;

int MPXDeltaStream(bool encode, FILE *input, FILE *base, FILE *output, bool ignoreChecksum) {
    xd3_stream stream = {0};
    xd3_source source = {0};
    xd3_config config;
    xd3_init_config(&config, XD3_ADLER32 | (ignoreChecksum ? XD3_ADLER32_NOVER : 0));
    config.winsize = blockSize;
    int status = xd3_config_stream(&stream, &config);
    uint8_t *buffer = malloc(blockSize);
    uint8_t *sourceBuffer = malloc(blockSize);
    struct stat info;
    if (status) goto done;
    if (!buffer || !sourceBuffer) { status = ENOMEM; goto done; }
    if (fstat(fileno(base), &info) || info.st_size < 0) { status = EIO; goto done; }
    source.blksize = blockSize;
    source.max_winsize = searchWindow;
    source.curblk = sourceBuffer;
    source.onblk = fread(sourceBuffer, 1, blockSize, base);
    if (ferror(base)) { status = EIO; goto done; }
    status = xd3_set_source_and_size(&stream, &source, info.st_size);
    if (status) goto done;

    for (;;) {
        size_t count = fread(buffer, 1, blockSize, input);
        if (ferror(input)) { status = EIO; break; }
        if (count < blockSize) xd3_set_flags(&stream, stream.flags | XD3_FLUSH);
        xd3_avail_input(&stream, buffer, count);
        while ((status = encode ? xd3_encode_input(&stream) : xd3_decode_input(&stream)) != XD3_INPUT) {
            switch (status) {
                case XD3_OUTPUT:
                    if (fwrite(stream.next_out, 1, stream.avail_out, output) != stream.avail_out) {
                        status = EIO;
                        goto done;
                    }
                    xd3_consume_output(&stream);
                    break;
                case XD3_GETSRCBLK:
                    if (source.getblkno > (uint64_t)info.st_size / blockSize ||
                        fseeko(base, (off_t)(source.getblkno * blockSize), SEEK_SET)) {
                        status = EIO;
                        goto done;
                    }
                    source.onblk = fread(sourceBuffer, 1, blockSize, base);
                    if (ferror(base)) { status = EIO; goto done; }
                    source.curblkno = source.getblkno;
                    break;
                case XD3_GOTHEADER:
                case XD3_WINSTART:
                case XD3_WINFINISH:
                    break;
                default:
                    goto done;
            }
        }
        if (count < blockSize) { status = xd3_close_stream(&stream); break; }
    }
done:
    xd3_free_stream(&stream);
    free(buffer);
    free(sourceBuffer);
    return status;
}
