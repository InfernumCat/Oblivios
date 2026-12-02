#import <UIKit/UIKit.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import "IOSBridge.h"

/* UIKit bridge. Folder access is copied into the app sandbox before the callback. */
static ios_game_folder_callback gCallback;
static char gPathUtf8[4096];

static UIWindow *gPickerWindow;
static UIWindow *gPreviousKeyWindow;
static void LBRestorePickerWindow(void);
static void LBPickerLog(NSString *message);
@interface LBGameFolderPicker : NSObject <UIDocumentPickerDelegate>
@end
static LBGameFolderPicker *gPicker;

@implementation LBGameFolderPicker
- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSURL *source = urls.firstObject;
    LBPickerLog([NSString stringWithFormat:@"DID PICK urls=%lu source=%@", (unsigned long)urls.count, source.absoluteString ?: @"nil"]);
    BOOL ok = NO;
    LBPickerLog(@"IMPORT BEGIN");
    NSString *parent = [NSHomeDirectory() stringByAppendingPathComponent:@"Documents/Oblivion"];
    NSString *dest = [parent stringByAppendingPathComponent:@"Game"];
    NSString *staging = [parent stringByAppendingPathComponent:@"Game.importing"];
    NSString *backup = [parent stringByAppendingPathComponent:@"Game.previous"];
    if (source) LBPickerLog([NSString stringWithFormat:@"SECURITY SCOPE start path=%@",source.path]);
    if (source && [source startAccessingSecurityScopedResource]) {
        NSFileManager *fm = NSFileManager.defaultManager;
        NSError *error = nil;
        BOOL parentOK=[fm createDirectoryAtPath:parent withIntermediateDirectories:YES attributes:nil error:&error]; LBPickerLog([NSString stringWithFormat:@"CREATE PARENT %@ error=%@",parentOK?@"OK":@"FAIL",error.localizedDescription?:@"none"]);
        [fm removeItemAtPath:staging error:nil];
        [fm removeItemAtPath:backup error:nil];
        NSURL *stageURL = [NSURL fileURLWithPath:staging isDirectory:YES];
        [fm createDirectoryAtURL:stageURL withIntermediateDirectories:YES attributes:nil error:&error];
        NSArray *items = error ? nil : [fm contentsOfDirectoryAtURL:source includingPropertiesForKeys:nil options:0 error:&error]; LBPickerLog([NSString stringWithFormat:@"SOURCE ENUM count=%lu error=%@",(unsigned long)items.count,error.localizedDescription?:@"none"]);
        if (!error) {
            ok = YES;
            for (NSURL *item in items) {
                LBPickerLog([NSString stringWithFormat:@"COPY ITEM begin %@",item.lastPathComponent]);
                NSURL *target = [stageURL URLByAppendingPathComponent:item.lastPathComponent];
                if (![fm copyItemAtURL:item toURL:target error:&error]) { LBPickerLog([NSString stringWithFormat:@"COPY ITEM FAILED %@ error=%@",item.lastPathComponent,error.localizedDescription?:@"none"]); ok = NO; break; } LBPickerLog([NSString stringWithFormat:@"COPY ITEM OK %@",item.lastPathComponent]);
            }
        }
        if (ok) {
            LBPickerLog(@"COPY COMPLETE; validating staged game files");
            NSString *exe = [staging stringByAppendingPathComponent:@"Oblivion.exe"];
            NSString *esm = [staging stringByAppendingPathComponent:@"Data/Oblivion.esm"];
            BOOL hasExe=[fm fileExistsAtPath:exe],hasEsm=[fm fileExistsAtPath:esm]; ok = hasExe && hasEsm; LBPickerLog([NSString stringWithFormat:@"STAGED VALIDATION exe=%@ esm=%@",hasExe?@"YES":@"NO",hasEsm?@"YES":@"NO"]);
            if (!ok) error = [NSError errorWithDomain:@"OblivionImport" code:1 userInfo:@{NSLocalizedDescriptionKey:@"Selected folder must contain Oblivion.exe and Data/Oblivion.esm."}];
        }
        if (ok && [fm fileExistsAtPath:dest]) ok = [fm moveItemAtPath:dest toPath:backup error:&error];
        if (ok) ok = [fm moveItemAtPath:staging toPath:dest error:&error];
        if (!ok && [fm fileExistsAtPath:backup] && ![fm fileExistsAtPath:dest]) [fm moveItemAtPath:backup toPath:dest error:nil];
        if (ok) [fm removeItemAtPath:backup error:nil];
        if (!ok) [fm removeItemAtPath:staging error:nil];
        LBPickerLog([NSString stringWithFormat:@"COPY RESULT ok=%@ error=%@ dest=%@", ok ? @"YES" : @"NO", error.localizedDescription ?: @"none",dest]);
        [source stopAccessingSecurityScopedResource];
    }
    if (ok) [dest getCString:gPathUtf8 maxLength:sizeof(gPathUtf8) encoding:NSUTF8StringEncoding];
    ios_game_folder_callback cb = gCallback;
    gCallback = NULL;
    LBPickerLog([NSString stringWithFormat:@"IMPORT %@", ok ? @"SUCCESS" : @"FAILED"]);
    if (cb) cb(ok ? gPathUtf8 : NULL, ok);
    LBRestorePickerWindow();
}
- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)controller {
    ios_game_folder_callback cb = gCallback;
    gCallback = NULL;
    LBPickerLog(@"USER CANCELLED picker delegate");
    if (cb) cb(NULL, 0);
    LBRestorePickerWindow();
}
@end



static void LBRestorePickerWindow(void) { if (gPickerWindow) { gPickerWindow.hidden = YES; gPickerWindow.rootViewController = nil; gPickerWindow = nil; } if (gPreviousKeyWindow) { [gPreviousKeyWindow makeKeyAndVisible]; gPreviousKeyWindow = nil; } }

static int gPickerAttempts = 0;
static void LBPickerLog(NSString *message) {
    NSLog(@"[OblivionPicker] %@", message);
    NSString *logs = [[NSHomeDirectory() stringByAppendingPathComponent:@"Documents/Oblivion"] stringByAppendingPathComponent:@"Logs"];
    [[NSFileManager defaultManager] createDirectoryAtPath:logs withIntermediateDirectories:YES attributes:nil error:nil];
    NSString *path = [logs stringByAppendingPathComponent:@"oblivion-startup.log"];
    NSString *line = [NSString stringWithFormat:@"%@ PICKER: %@\n", [NSDate date], message];
    NSData *data = [line dataUsingEncoding:NSUTF8StringEncoding];
    NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:path];
    if (!fh) { [[NSFileManager defaultManager] createFileAtPath:path contents:nil attributes:nil]; fh=[NSFileHandle fileHandleForWritingAtPath:path]; }
    if (fh) { [fh seekToEndOfFile]; [fh writeData:data]; [fh closeFile]; }
}
static void LBAttemptPresentPicker(void) {
    if (!gCallback) return;
    UIApplication *app = UIApplication.sharedApplication;
    UIWindowScene *activeScene = nil;
    UIWindow *window = nil;
    UIViewController *root = nil;
    for (UIScene *scene in app.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class] || scene.activationState != UISceneActivationStateForegroundActive) continue;
        activeScene = (UIWindowScene *)scene;
        for (UIWindow *candidate in activeScene.windows) {
            if (!candidate.hidden && candidate.rootViewController) {
                if (candidate.isKeyWindow) { window = candidate; break; }
                if (!window) window = candidate;
            }
        }
        if (window) break;
    }
    root = window.rootViewController;
    while (root.presentedViewController && !root.presentedViewController.isBeingDismissed) root = root.presentedViewController;
    if (!activeScene || !window || !root || !root.view.window) {
        gPickerAttempts++;
        LBPickerLog([NSString stringWithFormat:@"WAIT attempt=%d scene=%@ window=%@ root=%@ activation=%ld", gPickerAttempts, activeScene ? @"YES" : @"NO", window ? @"YES" : @"NO", root ? NSStringFromClass(root.class) : @"nil", activeScene ? (long)activeScene.activationState : -1L]);
        if (gPickerAttempts < 40) { dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25*NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ LBAttemptPresentPicker(); }); return; }
        LBPickerLog(@"FAILED: no active scene/root after 10 seconds");
        ios_game_folder_callback cb=gCallback; gCallback=NULL; if (cb) cb(NULL,0); return;
    }
    LBPickerLog([NSString stringWithFormat:@"PRESENT on %@ root=%@", NSStringFromClass(window.class), NSStringFromClass(root.class)]);
    gPicker = [LBGameFolderPicker new];
    UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[UTTypeFolder] asCopy:NO];
    picker.delegate = gPicker;
    picker.allowsMultipleSelection = NO;
    [root presentViewController:picker animated:YES completion:^{ LBPickerLog([NSString stringWithFormat:@"PRESENT COMPLETED presented=%@", picker.presentingViewController ? @"YES" : @"NO"]); }];
}
extern "C" void ios_present_game_folder_picker(ios_game_folder_callback callback) {
    gCallback = callback;
    gPickerAttempts = 0;
    LBPickerLog(@"REQUEST received; waiting for foreground-active scene");
    dispatch_async(dispatch_get_main_queue(), ^{ LBAttemptPresentPicker(); });
}
extern "C" const char *ios_default_game_path(void) {
    NSString *p = [NSHomeDirectory() stringByAppendingPathComponent:@"Documents/Oblivion/Game"];
    [p getCString:gPathUtf8 maxLength:sizeof(gPathUtf8) encoding:NSUTF8StringEncoding];
    return gPathUtf8;
}
extern "C" const char *ios_default_save_path(void) {
    NSString *p = [NSHomeDirectory() stringByAppendingPathComponent:@"Documents/Oblivion/Save"];
    [NSFileManager.defaultManager createDirectoryAtPath:p withIntermediateDirectories:YES attributes:nil error:nil];
    [p getCString:gPathUtf8 maxLength:sizeof(gPathUtf8) encoding:NSUTF8StringEncoding];
    return gPathUtf8;
}


/* Touch feedback for the virtual controller. UIKit feedback generators must
 * be driven on the main queue; keep one generator per intensity for reuse. */
extern "C" void ios_haptic_impact(int strength) {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (@available(iOS 10.0, *)) {
            static UIImpactFeedbackGenerator *light = nil;
            static UIImpactFeedbackGenerator *medium = nil;
            static UIImpactFeedbackGenerator *heavy = nil;
            UIImpactFeedbackGenerator *generator = nil;
            if (strength >= 2) {
                if (!heavy) heavy = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleHeavy];
                generator = heavy;
            } else if (strength == 1) {
                if (!medium) medium = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];
                generator = medium;
            } else {
                if (!light) light = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
                generator = light;
            }
            [generator prepare];
            [generator impactOccurred];
        }
    });
}

/* NSProcessInfo thermal state: nominal=0, fair=1, serious=2, critical=3.
 * The runtime uses this to lower its frame-rate target before iOS applies
 * more aggressive system-wide throttling. */
extern "C" int ios_get_thermal_state(void) {
    if (@available(iOS 11.0, *))
        return (int)NSProcessInfo.processInfo.thermalState;
    return 0;
}
