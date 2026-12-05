#import "MPEngine.h"
#include <sys/stat.h>

PatchFormat MPIdentifyPatch(NSString *path) {
    struct stat info;
    if (stat(path.fileSystemRepresentation, &info) || !S_ISREG(info.st_mode)) return UNKNOWNPAT;
    FILE *file = fopen(path.fileSystemRepresentation, "rb");
    if (!file) return UNKNOWNPAT;
    unsigned char header[8] = {0};
    size_t n = fread(header, 1, sizeof(header), file);
    fclose(file);
    if (n >= 8 && !memcmp(header, "BSDIFF40", 8)) return BSDIFFPAT;
    if (n >= 6 && !memcmp(header, "NINJA2", 6)) return RUPPAT;
    if (n >= 5 && !memcmp(header, "PATCH", 5)) return IPSPAT;
    if (n >= 5 && !memcmp(header, "PPF", 3)) return PPFPAT;
    if (n >= 4 && !memcmp(header, "BPS1", 4)) return BPSPAT;
    if (n >= 4 && !memcmp(header, "UPS1", 4)) return UPSPAT;
    if (n >= 4 && !memcmp(header, "\xD6\xC3\xC4", 3)) return XDELTAPAT;
    return UNKNOWNPAT;
}

PatchFormat MPOutputFormat(NSString *path) {
    NSDictionary *formats = @{@"ips": @(IPSPAT), @"bps": @(BPSDELTA), @"ppf": @(PPFPAT),
                              @"dat": @(XDELTAPAT), @"delta": @(XDELTAPAT), @"xdelta": @(XDELTAPAT),
                              @"bsdiff": @(BSDIFFPAT), @"bdf": @(BSDIFFPAT)};
    return [formats[path.pathExtension.lowercaseString] integerValue];
}
