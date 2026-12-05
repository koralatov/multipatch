#import "MPJob.h"
#import "Worker/MPWorkerProtocol.h"
#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>

@interface MPJob ()
@property (strong) NSXPCConnection *connection;
@property (strong) NSURL *directory;
@property (strong) NSURL *stage;
@property (strong) NSURL *destination;
@property (strong) NSFileHandle *output;
@property (copy) void (^completion)(BOOL, NSString *);
@end

@implementation MPJob
- (void)finish:(BOOL)success message:(NSString *)message {
    if (!self.completion) return;
    if (success && (fsync(self.output.fileDescriptor) ||
                    rename(self.stage.fileSystemRepresentation, self.destination.fileSystemRepresentation))) {
        success = NO;
        message = @"The completed file could not be saved.";
    }
    void (^completion)(BOOL, NSString *) = self.completion;
    self.completion = nil;
    [self.connection invalidate];
    self.connection = nil;
    self.output = nil;
    if (self.directory) [NSFileManager.defaultManager removeItemAtURL:self.directory error:NULL];
    completion(success, message);
}

- (void)cancel { [self finish:NO message:@"Cancelled."]; }

- (void)startCreating:(BOOL)create format:(PatchFormat)format first:(NSURL *)first second:(NSURL *)second
          destination:(NSURL *)destination ignoreChecksum:(BOOL)ignore
           completion:(void (^)(BOOL, NSString *))completion {
    self.completion = completion;
    self.destination = destination;
    NSError *error = nil;
    NSFileHandle *a = [NSFileHandle fileHandleForReadingFromURL:first error:&error];
    NSFileHandle *b = [NSFileHandle fileHandleForReadingFromURL:second error:&error];
    struct stat one, two, out;
    if (!a || !b || fstat(a.fileDescriptor, &one) || fstat(b.fileDescriptor, &two) ||
        !S_ISREG(one.st_mode) || !S_ISREG(two.st_mode)) {
        [self finish:NO message:error.localizedDescription ?: @"Choose two regular input files."];
        return;
    }
    if (!stat(destination.fileSystemRepresentation, &out) &&
        (!S_ISREG(out.st_mode) || (one.st_dev == out.st_dev && one.st_ino == out.st_ino) ||
                                  (two.st_dev == out.st_dev && two.st_ino == out.st_ino))) {
        [self finish:NO message:@"Choose an output separate from both inputs."];
        return;
    }
    self.directory = [NSFileManager.defaultManager URLForDirectory:NSItemReplacementDirectory
        inDomain:NSUserDomainMask appropriateForURL:destination create:YES error:&error];
    if (!self.directory) { [self finish:NO message:error.localizedDescription]; return; }
    self.stage = [self.directory URLByAppendingPathComponent:@"result"];
    int fd = open(self.stage.fileSystemRepresentation, O_RDWR | O_CREAT | O_EXCL, 0600);
    if (fd < 0) { [self finish:NO message:@"Cannot prepare the destination."]; return; }
    self.output = [[NSFileHandle alloc] initWithFileDescriptor:fd closeOnDealloc:YES];
    self.connection = [[NSXPCConnection alloc] initWithServiceName:@"com.koralatov.MultiPatch.Worker"];
    self.connection.remoteObjectInterface = [NSXPCInterface interfaceWithProtocol:@protocol(MPWorkerProtocol)];
    void (^reply)(BOOL, NSString *) = ^(BOOL ok, NSString *msg) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self finish:ok message:msg]; });
    };
    self.connection.interruptionHandler = ^{ reply(NO, @"The patch worker stopped before finishing."); };
    [self.connection resume];
    id<MPWorkerProtocol> worker = [self.connection remoteObjectProxyWithErrorHandler:^(NSError *e) {
        reply(NO, e.localizedDescription);
    }];
    [worker runWithFirst:a second:b output:self.output firstExtension:first.pathExtension
         secondExtension:second.pathExtension create:create format:format ignoreChecksum:ignore reply:reply];
}
@end

PatchFormat MPEncoder(NSString *extension, BOOL linear) {
    return linear ? BPSPAT : MPOutputFormat([@"patch" stringByAppendingPathExtension:extension]);
}

NSString *MPPatchTypeName(NSString *path) {
    switch (MPIdentifyPatch(path)) {
        case BPSPAT: return @"BPS";
        case IPSPAT: return @"IPS";
        case UPSPAT: return @"UPS";
        case PPFPAT: return @"PPF";
        case XDELTAPAT: return @"XDelta";
        case BSDIFFPAT: return @"BSDiff";
        case RUPPAT: return @"Ninja (RUP)";
        default: return @"";
    }
}
