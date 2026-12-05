//
//  CreationController.mm
//  MultiPatch
//

#import "MPCreationWindow.h"
#import "XDeltaAdapter.h"
#import "IPSAdapter.h"
#import "PPFAdapter.h"
#import "BSdiffAdapter.h"
#import "BPSAdapter.h"
#import "UPSAdapter.h"
#import "MPPatchResult.h"

@implementation MPCreationWindow

-(void)close{
    [super close];
    [[NSApplication sharedApplication] terminate:nil];
}

-(void)makeKeyAndOrderFront:(id)sender{
    [super makeKeyAndOrderFront:sender];
    txtOrigFile.acceptFileDrop = ^BOOL(NSURL * target) {
        [self setOriginalFile:target];
        return YES;
    };
    txtModFile.acceptFileDrop = ^BOOL(NSURL * target) {
        [self setModifiedFile:target];
        return YES;
    };
}

-(void)orderOut:(id)sender{
    [super orderOut:sender]; //This is what you do when you order a pizza
    txtOrigFile.acceptFileDrop = nil;
    txtModFile.acceptFileDrop = nil;
}

-(void)setOriginalFile:(NSURL*)original{
    NSString* selfile = [original path];
    [txtOrigFile setStringValue:selfile];
}

- (IBAction)btnPickOrig:(id)sender {
    NSOpenPanel *fbox = [NSOpenPanel openPanel];
    [fbox beginSheetModalForWindow:self completionHandler:^(NSInteger result) {
        if(result == NSOKButton){
            [self setOriginalFile:[[fbox URLs] objectAtIndex:0]];
        }
    }];
}

-(void)setModifiedFile:(NSURL*)modified{
    NSString* selfile = [modified path];
    [txtModFile setStringValue:selfile];
}

- (IBAction)btnPickModified:(id)sender{
    NSOpenPanel *fbox = [NSOpenPanel openPanel];
    [fbox beginSheetModalForWindow:self completionHandler:^(NSInteger result) {
        if(result == NSOKButton){
            [self setModifiedFile:[[fbox URLs] objectAtIndex:0]];
        }
    }];
}

- (IBAction)btnPickOutput:(id)sender{
    NSSavePanel *fbox = [NSSavePanel savePanel];
	[fbox setExtensionHidden:NO];
    [ddFormats removeAllItems];
    //Put Delta BPS on top because it's the preferred format.
    [ddFormats addItemWithTitle:@"Delta BPS Patch (*.bps)"];
    [ddFormats addItemWithTitle:@"Linear BPS Patch (*.bps)"];
    //[ddFormats addItemWithTitle:@"UPS Patch (*.ups)"];
    //FLIPS does not create UPS. It's deprecated anyway, so use BPS instead
    [ddFormats addItemWithTitle:@"IPS Patch (*.ips)"];
    [ddFormats addItemWithTitle:@"PPF Patch (*.ppf)"];
    [ddFormats addItemWithTitle:@"XDelta Patch (*.delta)"];
    [ddFormats addItemWithTitle:@"BSDiff Patch (*.bdf)"];
    [fbox setAccessoryView:vwFormatPicker];
    [fbox beginSheetModalForWindow:self completionHandler:^(NSInteger result) {
        [self selOutputPanelEnd:fbox returnCode:result];
    }];
}

- (void)selOutputPanelEnd:(NSSavePanel*)panel returnCode:(long)returnCode{
	if(returnCode == NSOKButton){
		NSString* selfile = [[panel URL] path];
        static const PatchFormat formats[] = {BPSDELTA, BPSPAT, IPSPAT, PPFPAT, XDELTAPAT, BSDIFFPAT};
        NSArray *extensions = @[@"bps", @"bps", @"ips", @"ppf", @"delta", @"bdf"];
        NSInteger index = ddFormats.indexOfSelectedItem;
        if (index < 0 || index >= (NSInteger)extensions.count) return;
        NSString *ext = extensions[index];
        if (![selfile.pathExtension.lowercaseString isEqualToString:ext])
            selfile = [selfile stringByAppendingPathExtension:ext];
        currentFormat = formats[index];
        [txtPatchFile setStringValue:selfile];
        [lblPatchFormat setStringValue:ddFormats.titleOfSelectedItem];
        [btnCreatePatch setEnabled:YES];
	}
}

- (IBAction)btnCreatePatch:(id)sender{
    NSFileManager *fileManager = [NSFileManager defaultManager];
	NSString *origPath = [txtOrigFile stringValue];
	NSString *modPath = [txtModFile stringValue];
	NSString *patchPath = [txtPatchFile stringValue];
	//NSRange lastSlash = [patchPath rangeOfString:@"/" options:NSBackwardsSearch];
	
	if([fileManager fileExistsAtPath:origPath] && [fileManager fileExistsAtPath:modPath]){
		if([origPath length] > 0 && [modPath length] > 0 && [patchPath length] > 0){
			[lblStatus setStringValue:@"Now creating patch..."];
			[NSApp beginSheet:pnlPatching modalForWindow:self modalDelegate:nil didEndSelector:nil contextInfo:nil];
            //Make a sheet
            [barProgress setUsesThreadedAnimation:YES]; //Make sure it animates.
			[barProgress startAnimation:self];
			MPPatchResult* errMsg = [self CreatePatch:origPath :modPath :patchPath];
			[barProgress stopAnimation:self];
			[NSApp endSheet:pnlPatching]; //Tell the sheet we're done.
			[pnlPatching orderOut:self]; //Lets hide the sheet.
			
			if(errMsg == nil){
				NSRunAlertPanel(@"Finished!",@"The patch was created sucessfully!",@"Okay",nil,nil);
			}
            else if(errMsg.IsWarning){
                NSRunAlertPanel(@"Patch creation finished with warning.", errMsg.Message, @"Okay", nil, nil);
                [errMsg release];
                errMsg = nil;
            }
			else{
				NSRunAlertPanel(@"Patch creation failed.", errMsg.Message, @"Okay", nil, nil);
				[errMsg release];
				errMsg = nil;
			}
		}
		else{
			NSRunAlertPanel(@"Not ready yet",@"All of the files above must be chosen before patching is possible.",@"Okay",nil,nil);
		}
	}
	else{
		NSRunAlertPanel(@"Input file(s) not found",@"The input files must be selected and should exist.",@"Okay",nil,nil);	
	}
}

- (IBAction)btnApplyMode:(id)sender {
    mbFlipWindow* flipper = [MPPatchWindow flipper];
    flipper.flipRight = NO;
    [flipper flip:self to:wndApplyPatch];
}

- (MPPatchResult*)CreatePatch:(NSString*)origFile :(NSString*)modFile :(NSString*)createFile{
    return MPRunPatch(YES, currentFormat, origFile, modFile, createFile);
}
@end
