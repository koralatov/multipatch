// Exercise the same XPC client used by the SwiftUI window from a signed test app.
#import "MPJob.h"

static BOOL runJob(BOOL create, NSURL *first, NSURL *second, NSURL *output) {
    MPJob *job = [MPJob new];
    __block BOOL done = NO, success = NO;
    [job startCreating:create format:BPSDELTA first:first second:second destination:output
        ignoreChecksum:NO completion:^(BOOL ok, NSString *message) {
            success = ok;
            done = YES;
            if (!ok) NSLog(@"%@", message);
        }];
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:30];
    while (!done && deadline.timeIntervalSinceNow > 0) {
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    }
    if (!done) [job cancel];
    return success;
}

int main(int argc, const char **argv) {
    @autoreleasepool {
        if (argc != 2) return 1;
        NSURL *dir = [NSURL fileURLWithPath:@(argv[1]) isDirectory:YES];
        NSURL *original = [dir URLByAppendingPathComponent:@"original"];
        NSURL *modified = [dir URLByAppendingPathComponent:@"modified"];
        NSURL *patch = [dir URLByAppendingPathComponent:@"patch"];
        NSURL *result = [dir URLByAppendingPathComponent:@"result"];
        NSData *a = [@"original" dataUsingEncoding:NSUTF8StringEncoding];
        NSData *b = [@"modified" dataUsingEncoding:NSUTF8StringEncoding];
        return !([a writeToURL:original atomically:YES] && [b writeToURL:modified atomically:YES] &&
                 runJob(YES, original, modified, patch) && runJob(NO, patch, original, result) &&
                 [[NSData dataWithContentsOfURL:result] isEqual:b]);
    }
}
