#import <UIKit/UIKit.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import "IOSBridge.h"

/* UIKit bridge. Folder access is copied into the app sandbox before the callback. */
static ios_game_folder_callback gCallback;
static char gPathUtf8[4096];

@interface LBGameFolderPicker : NSObject <UIDocumentPickerDelegate>
@end
@implementation LBGameFolderPicker
- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSURL *source = urls.firstObject;
    BOOL ok = NO;
    NSString *parent = [NSHomeDirectory() stringByAppendingPathComponent:@"Documents/Oblivion"];
    NSString *dest = [parent stringByAppendingPathComponent:@"Game"];
    NSString *staging = [parent stringByAppendingPathComponent:@"Game.importing"];
    NSString *backup = [parent stringByAppendingPathComponent:@"Game.previous"];
    if (source && [source startAccessingSecurityScopedResource]) {
        NSFileManager *fm = NSFileManager.defaultManager;
        NSError *error = nil;
        [fm createDirectoryAtPath:parent withIntermediateDirectories:YES attributes:nil error:&error];
        [fm removeItemAtPath:staging error:nil];
        [fm removeItemAtPath:backup error:nil];
        NSURL *stageURL = [NSURL fileURLWithPath:staging isDirectory:YES];
        [fm createDirectoryAtURL:stageURL withIntermediateDirectories:YES attributes:nil error:&error];
        NSArray *items = error ? nil : [fm contentsOfDirectoryAtURL:source includingPropertiesForKeys:nil options:0 error:&error];
        if (!error) {
            ok = YES;
            for (NSURL *item in items) {
                NSURL *target = [stageURL URLByAppendingPathComponent:item.lastPathComponent];
                if (![fm copyItemAtURL:item toURL:target error:&error]) { ok = NO; break; }
            }
        }
        if (ok) {
            NSString *exe = [staging stringByAppendingPathComponent:@"Oblivion.exe"];
            NSString *esm = [staging stringByAppendingPathComponent:@"Data/Oblivion.esm"];
            ok = [fm fileExistsAtPath:exe] && [fm fileExistsAtPath:esm];
            if (!ok) error = [NSError errorWithDomain:@"OblivionImport" code:1 userInfo:@{NSLocalizedDescriptionKey:@"Selected folder must contain Oblivion.exe and Data/Oblivion.esm."}];
        }
        if (ok && [fm fileExistsAtPath:dest]) ok = [fm moveItemAtPath:dest toPath:backup error:&error];
        if (ok) ok = [fm moveItemAtPath:staging toPath:dest error:&error];
        if (!ok && [fm fileExistsAtPath:backup] && ![fm fileExistsAtPath:dest]) [fm moveItemAtPath:backup toPath:dest error:nil];
        if (ok) [fm removeItemAtPath:backup error:nil];
        if (!ok) [fm removeItemAtPath:staging error:nil];
        [source stopAccessingSecurityScopedResource];
    }
    if (ok) [dest getCString:gPathUtf8 maxLength:sizeof(gPathUtf8) encoding:NSUTF8StringEncoding];
    ios_game_folder_callback cb = gCallback;
    gCallback = NULL;
    if (cb) cb(ok ? gPathUtf8 : NULL, ok);
}
- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)controller {
    ios_game_folder_callback cb = gCallback;
    gCallback = NULL;
    if (cb) cb(NULL, 0);
}
@end

static LBGameFolderPicker *gPicker;

extern "C" void ios_present_game_folder_picker(ios_game_folder_callback callback) {
    gCallback = callback;
    dispatch_async(dispatch_get_main_queue(), ^{
        UIWindow *window = nil;
        for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
            if (scene.activationState != UISceneActivationStateForegroundActive ||
                ![scene isKindOfClass:[UIWindowScene class]]) continue;
            for (UIWindow *candidate in ((UIWindowScene *)scene).windows) {
                if (candidate.isKeyWindow) { window = candidate; break; }
            }
            if (window) break;
        }
        UIViewController *root = window.rootViewController;
        while (root.presentedViewController && !root.presentedViewController.isBeingDismissed) root = root.presentedViewController;
        if (!root) { if (gCallback) { ios_game_folder_callback cb=gCallback; gCallback=NULL; cb(NULL,0); } return; }
        gPicker = [LBGameFolderPicker new];
        UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[UTTypeFolder] asCopy:NO];
        picker.delegate = gPicker;
        picker.allowsMultipleSelection = NO;
        [root presentViewController:picker animated:YES completion:nil];
    });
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
