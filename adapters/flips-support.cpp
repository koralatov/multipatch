#include "flips.h"
#include <cerrno>
#include <fcntl.h>
#include <unistd.h>

file* file::create(const char *filename) { return file::create_libc(filename); }
filemap* filemap::create(const char *filename) { return filemap::create_fallback(filename); }

// Floating IPS reports write errors through append(). Avoid leaving an unchecked
// buffered write for the destructor, which cannot report a failure.
class PatchWriter final : public filewrite {
    int fd;
public:
    explicit PatchWriter(int descriptor) : fd(descriptor) {}
    ~PatchWriter() override { close(fd); }
    bool append(const uint8_t *data, size_t length) override {
        while (length) {
            ssize_t n = writeBytes(data, length);
            if (n < 0 && errno == EINTR) continue;
            if (n <= 0) return false;
            data += n;
            length -= n;
        }
        return true;
    }
private:
    ssize_t writeBytes(const uint8_t *data, size_t length) {
        const size_t maxWrite = 1024 * 1024;
        return ::write(fd, data, length < maxWrite ? length : maxWrite);
    }
};

filewrite* filewrite::create(const char *filename) {
    int fd = open(filename, O_CREAT | O_TRUNC | O_WRONLY, 0600);
    return fd < 0 ? nullptr : new PatchWriter(fd);
}

#include "FlipsBridge.h"

MPFlipsResult MPFlipsRun(MPFlipsOperation operation, const char *first, const char *second, const char *output) {
    // An empty manifest name prevents BPS creation from importing a neighbouring XML file.
    manifestinfo manifest = {false, false, operation == MPFlipsApply || operation == MPFlipsCreateIPS ? nullptr : ""};
    errorinfo result;
    switch (operation) {
        case MPFlipsApply: result = ApplyPatch(first, second, true, output, &manifest, false); break;
        case MPFlipsCreateIPS: result = CreatePatch(first, second, ty_ips, &manifest, output); break;
        case MPFlipsCreateDelta: result = CreatePatch(first, second, ty_bps, &manifest, output); break;
        case MPFlipsCreateLinear: result = CreatePatch(first, second, ty_bps_linear, &manifest, output); break;
        default: return { MPFlipsFailure, "Unsupported operation." };
    }
    if (result.level == el_ok) return { MPFlipsSuccess, nullptr };
    return { result.level < el_notthis ? MPFlipsWarning : MPFlipsFailure, result.description };
}
