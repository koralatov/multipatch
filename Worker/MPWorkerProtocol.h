#import <Foundation/Foundation.h>

@protocol MPWorkerProtocol
- (void)runWithFirst:(NSFileHandle *)first second:(NSFileHandle *)second output:(NSFileHandle *)output
      firstExtension:(NSString *)firstExtension secondExtension:(NSString *)secondExtension
              create:(BOOL)create format:(NSInteger)format ignoreChecksum:(BOOL)ignore
               reply:(void (^)(BOOL success, NSString *message))reply;
@end
