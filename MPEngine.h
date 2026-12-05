#import <Foundation/Foundation.h>
#import "MPPatchResult.h"

typedef NS_ENUM(NSInteger, PatchFormat) {
    UNKNOWNPAT, UPSPAT, XDELTAPAT, IPSPAT, PPFPAT, BSDIFFPAT, BPSPAT, BPSDELTA, RUPPAT
};

FOUNDATION_EXPORT PatchFormat MPIdentifyPatch(NSString *path);
FOUNDATION_EXPORT PatchFormat MPOutputFormat(NSString *path);
FOUNDATION_EXPORT MPPatchResult *MPRunPatch(BOOL create, PatchFormat format,
                                            NSString *first, NSString *second, NSString *destination);
