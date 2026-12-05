#import "XDeltaAdapter.h"
#import "MPSettings.h"
#include "MPXDeltaStream.h"
#include <errno.h>

static MPPatchResult *run(BOOL encode, NSString *input, NSString *base, NSString *destination) {
    FILE *source = fopen(base.fileSystemRepresentation, "rb");
    FILE *data = fopen(input.fileSystemRepresentation, "rb");
    FILE *output = source && data ? fopen(destination.fileSystemRepresentation, "wb") : NULL;
    BOOL ignore = !encode && MPSettings.IgnoreXDeltaChecksum;
    int status = output ? MPXDeltaStream(encode, data, source, output, ignore) : EIO;
    if (output && fclose(output)) status = EIO;
    if (source) fclose(source);
    if (data) fclose(data);
    if (status) return [MPPatchResult newMessage:[NSString stringWithFormat:@"XDelta %@ failed (%d). Check the files and available disk space.", encode ? @"creation" : @"application", status] isWarning:NO];
    return ignore ? [MPPatchResult newMessage:@"The patch was applied with checksum verification disabled." isWarning:YES] : nil;
}

@implementation XDeltaAdapter
+(MPPatchResult*)ApplyPatch:(NSString*)patch toFile:(NSString*)input andCreate:(NSString*)output {
    return run(NO, patch, input, output);
}
+(MPPatchResult*)CreatePatch:(NSString*)orig withMod:(NSString*)modify andCreate:(NSString*)output {
    return run(YES, modify, orig, output);
}
@end
