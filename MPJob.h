#import <Foundation/Foundation.h>
#import "MPEngine.h"

NS_ASSUME_NONNULL_BEGIN
FOUNDATION_EXPORT PatchFormat MPEncoder(NSString *extension, BOOL linear);
FOUNDATION_EXPORT NSString *MPPatchTypeName(NSString *path);

@interface MPJob : NSObject
- (void)startCreating:(BOOL)create format:(PatchFormat)format first:(NSURL *)first second:(NSURL *)second
          destination:(NSURL *)destination ignoreChecksum:(BOOL)ignore
           completion:(void (^)(BOOL success, NSString *message))completion
    NS_SWIFT_NAME(start(create:format:first:second:destination:ignoreChecksum:completion:));
- (void)cancel;
@end
NS_ASSUME_NONNULL_END
