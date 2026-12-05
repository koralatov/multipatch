//
//  BPSAdapter.m
//  MultiPatch
//

#import "BPSAdapter.h"
#include "flips/flips.h"

@implementation BPSAdapter
+(MPPatchResult*)ApplyPatch:(NSString*)patch toFile:(NSString*)input andCreate:(NSString*)output{
    struct manifestinfo manifestinfo={false, false, NULL};
    errorinfo result = ApplyPatch([patch fileSystemRepresentation],
                                  [input fileSystemRepresentation], YES,
                                  [output fileSystemRepresentation], &manifestinfo, NO);
    
    if(result.level > el_ok && result.level < el_notthis){
        return [MPPatchResult newMessage:[@"Warning: " stringByAppendingFormat:@"%s", result.description] isWarning:YES];
    }
    else if(result.level != el_ok){
        return [MPPatchResult newMessage:[@"Failed to apply BPS patch: " stringByAppendingFormat:@"%s", result.description] isWarning:NO];
    }
    return nil;
}

+(MPPatchResult*)CreatePatchLinear:(NSString*)orig withMod:(NSString*)modify andCreate:(NSString*)output{
    // An empty manifest path disables the legacy sidecar lookup.
    struct manifestinfo manifestinfo={false, false, ""};
    errorinfo result = CreatePatch([orig fileSystemRepresentation], [modify fileSystemRepresentation], patchtype::ty_bps_linear, &manifestinfo, [output fileSystemRepresentation]);
    
    if(result.level > el_ok && result.level < el_notthis){
        return [MPPatchResult newMessage:[@"Warning: " stringByAppendingFormat:@"%s", result.description] isWarning:YES];
    }
    else if(result.level != el_ok){
        return [MPPatchResult newMessage:[@"Failed to create BPS patch: " stringByAppendingFormat:@"%s", result.description] isWarning:NO];
    }
    return nil;
}

+(MPPatchResult*)CreatePatchDelta:(NSString*)orig withMod:(NSString*)modify andCreate:(NSString*)output{
    // An empty manifest path disables the legacy sidecar lookup.
    struct manifestinfo manifestinfo={false, false, ""};
    errorinfo result = CreatePatch([orig fileSystemRepresentation], [modify fileSystemRepresentation], patchtype::ty_bps, &manifestinfo, [output fileSystemRepresentation]);
    
    if(result.level > el_ok && result.level < el_notthis){
        return [MPPatchResult newMessage:[@"Warning: " stringByAppendingFormat:@"%s", result.description] isWarning:YES];
    }
    else if(result.level != el_ok){
        return [MPPatchResult newMessage:[@"Failed to create BPS patch: " stringByAppendingFormat:@"%s", result.description] isWarning:NO];
    }
    return nil;
}
@end
