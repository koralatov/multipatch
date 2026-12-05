#import <Foundation/Foundation.h>
#import "MPEngine.h"

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        BOOL create = argc == 5 && !strcmp(argv[1], "--create");
        if (argc != 5 || (!create && strcmp(argv[1], "--apply"))) {
            fprintf(stderr, "Usage: cmdMultiPatch --apply patch original output\n"
                            "       cmdMultiPatch --create original modified patch\n");
            return 1;
        }
        NSFileManager *fm = [NSFileManager defaultManager];
        NSString *first = [fm stringWithFileSystemRepresentation:argv[2] length:strlen(argv[2])];
        NSString *second = [fm stringWithFileSystemRepresentation:argv[3] length:strlen(argv[3])];
        NSString *output = [fm stringWithFileSystemRepresentation:argv[4] length:strlen(argv[4])];
        MPPatchResult *result = MPRunPatch(create, MPOutputFormat(output), first, second, output);
        if (result) fprintf(stderr, "%s\n", result.Message.UTF8String);
        if (result && !result.IsWarning) return 1;
        puts(create ? "Patch created!" : "Done patching!");
        return 0;
    }
}
