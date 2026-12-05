#import "MPEngine.h"
#import "XDeltaAdapter.h"
#import "IPSAdapter.h"
#import "BPSAdapter.h"
#import "UPSAdapter.h"
#import "RUPAdapter.h"
#import "PPFAdapter.h"
#import "BSdiffAdapter.h"
#include <sys/stat.h>
#include <unistd.h>

PatchFormat MPIdentifyPatch(NSString *path) {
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

static MPPatchResult *failure(NSString *message) {
    return [MPPatchResult newMessage:message isWarning:NO];
}

static MPPatchResult *process(BOOL create, PatchFormat format, NSString *a, NSString *b, NSString *output) {
    switch (format) {
        case BPSDELTA: return [BPSAdapter CreatePatchDelta:a withMod:b andCreate:output];
        case BPSPAT: return create ? [BPSAdapter CreatePatchLinear:a withMod:b andCreate:output]
                                   : [BPSAdapter ApplyPatch:a toFile:b andCreate:output];
        case IPSPAT: return create ? [IPSAdapter CreatePatch:a withMod:b andCreate:output]
                                   : [IPSAdapter ApplyPatch:a toFile:b andCreate:output];
        case PPFPAT: return create ? [PPFAdapter CreatePatch:a withMod:b andCreate:output]
                                   : [PPFAdapter ApplyPatch:a toFile:b andCreate:output];
        case BSDIFFPAT: return create ? [BSdiffAdapter CreatePatch:a withMod:b andCreate:output]
                                      : [BSdiffAdapter ApplyPatch:a toFile:b andCreate:output];
        case XDELTAPAT: return create ? [XDeltaAdapter CreatePatch:a withMod:b andCreate:output]
                                      : [XDeltaAdapter ApplyPatch:a toFile:b andCreate:output];
        case UPSPAT: if (!create) return [UPSAdapter ApplyPatch:a toFile:b andCreate:output]; break;
        case RUPPAT: if (!create) return [RUPAdapter ApplyPatch:a toFile:b andCreate:output]; break;
        default: break;
    }
    return failure(@"Unsupported patch format.");
}

static BOOL sameFile(struct stat a, struct stat b) {
    return a.st_dev == b.st_dev && a.st_ino == b.st_ino;
}

MPPatchResult *MPRunPatch(BOOL create, PatchFormat format, NSString *first, NSString *second, NSString *destination) {
    struct stat a, b, out;
    if (!first.length || !second.length || !destination.length ||
        stat(first.fileSystemRepresentation, &a) || !S_ISREG(a.st_mode) ||
        stat(second.fileSystemRepresentation, &b) || !S_ISREG(b.st_mode))
        return failure(@"Choose two readable input files and a destination.");
    if (!stat(destination.fileSystemRepresentation, &out) &&
        (!S_ISREG(out.st_mode) || sameFile(out, a) || sameFile(out, b)))
        return failure(@"Choose an output file separate from both inputs.");
    if (!create) format = MPIdentifyPatch(first);
    if (format == UNKNOWNPAT) return failure(@"Unsupported patch format.");
    NSString *parent = destination.stringByDeletingLastPathComponent;
    if (!parent.length) parent = @".";
    NSString *dir = [parent stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
    if (mkdir(dir.fileSystemRepresentation, 0700)) return failure(@"Cannot create a working folder beside the destination.");
    NSString *stage = [dir stringByAppendingPathComponent:@"output"];
    MPPatchResult *result = process(create, format, first, second, stage);
    if ((!result || result.IsWarning) && rename(stage.fileSystemRepresentation, destination.fileSystemRepresentation))
        result = failure(@"Cannot replace the destination with the completed file.");
    [[NSFileManager defaultManager] removeItemAtPath:dir error:NULL];
    return result;
}
