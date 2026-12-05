#import "MPWorkerProtocol.h"
#import "MPEngine.h"
#import "MPSettings.h"
#include <copyfile.h>
#include <fcntl.h>
#include <sys/clonefile.h>
#include <unistd.h>

// Only the supplied descriptors cross the sandbox boundary. Some codecs need
// independent seek positions and may reopen their inputs by filename.
static BOOL materialise(NSFileHandle *handle, NSString *path) {
    if (fclonefileat(handle.fileDescriptor, AT_FDCWD, path.fileSystemRepresentation, 0) == 0) return YES;
    int fd = open(path.fileSystemRepresentation, O_CREAT | O_EXCL | O_WRONLY, 0600);
    if (fd < 0) return NO;
    BOOL ok = fcopyfile(handle.fileDescriptor, fd, NULL, COPYFILE_DATA) == 0;
    return close(fd) == 0 && ok;
}

static NSString *inputName(NSString *base, NSString *ext) {
    // Floating IPS uses these two suffixes to recognise SNES copier headers.
    return [@[@"smc", @"sfc"] containsObject:ext.lowercaseString] ? [base stringByAppendingPathExtension:ext.lowercaseString] : base;
}

@interface MPWorker : NSObject <NSXPCListenerDelegate, MPWorkerProtocol>
@property (atomic) BOOL cancelled;
@end
@implementation MPWorker
- (BOOL)listener:(NSXPCListener *)listener shouldAcceptNewConnection:(NSXPCConnection *)connection {
    MPWorker *job = [MPWorker new];
    connection.exportedInterface = [NSXPCInterface interfaceWithProtocol:@protocol(MPWorkerProtocol)];
    connection.exportedObject = job;
    connection.invalidationHandler = ^{ job.cancelled = YES; };
    [connection resume];
    return YES;
}

- (void)runWithFirst:(NSFileHandle *)first second:(NSFileHandle *)second output:(NSFileHandle *)output
      firstExtension:(NSString *)ext1 secondExtension:(NSString *)ext2
              create:(BOOL)create format:(NSInteger)format ignoreChecksum:(BOOL)ignore
               reply:(void (^)(BOOL, NSString *))reply {
    NSFileManager *fm = NSFileManager.defaultManager;
    NSString *dir = [NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
    NSError *error = nil;
    BOOL ok = [fm createDirectoryAtPath:dir withIntermediateDirectories:NO
                             attributes:@{NSFilePosixPermissions:@0700} error:&error];
    NSString *a = [dir stringByAppendingPathComponent:inputName(@"first", ext1)];
    NSString *b = [dir stringByAppendingPathComponent:inputName(@"second", ext2)];
    NSString *out = [dir stringByAppendingPathComponent:@"result"];
    NSString *message = error.localizedDescription ?: @"Could not prepare the patch files.";
    if (ok && materialise(first, a) && materialise(second, b)) {
        MPPatchResult *result = nil;
        // The legacy encoders share process state. A cancelled client can
        // discard its destination immediately while an encoder winds down.
        @synchronized ([MPWorker class]) {
            if (!self.cancelled) {
                MPSettings.IgnoreXDeltaChecksum = ignore;
                result = MPRunPatch(create, (PatchFormat)format, a, b, out);
            }
        }
        ok = !self.cancelled && (!result || result.IsWarning);
        message = result.Message ?: @"";
        if (ok) {
            NSFileHandle *file = [NSFileHandle fileHandleForReadingAtPath:out];
            ok = file && fcopyfile(file.fileDescriptor, output.fileDescriptor, NULL, COPYFILE_DATA) == 0;
            if (!ok) message = @"Could not write the completed output.";
        }
    } else ok = NO;
    [fm removeItemAtPath:dir error:NULL];
    reply(ok, message);
}
@end

int main(void) {
    @autoreleasepool {
        __attribute__((objc_precise_lifetime)) MPWorker *worker = [MPWorker new];
        NSXPCListener *listener = NSXPCListener.serviceListener;
        listener.delegate = worker;
        [listener resume];
        (void)worker;
    }
    return 0;
}
