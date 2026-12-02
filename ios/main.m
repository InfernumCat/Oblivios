#include "native/metal_d3d9/LBMetalD3D9Experiment.h"
#import <UIKit/UIKit.h>
#define SDL_MAIN_HANDLED
#include <SDL_main.h>
#include <stdlib.h>
#include <stdbool.h>
#include <stdio.h>
#include <string.h>
#include "IOSBridge.h"
#import "LauncherSettings.h"
#include "native/LBMetalProbe.h"

extern int lb_runtime_main(int argc, char **argv);

static UIWindow *gDebugWindow;
static UILabel *gDebugLabel;
static int g_sceneActive = 0;


void LBSetDebugStatusLabel(UILabel *label) {
    gDebugLabel = label;
}

static NSString *LBDocumentsPath(void) {
    return [NSHomeDirectory() stringByAppendingPathComponent:@"Documents"];
}

static NSString *LBOblivionPath(void) {
    return [LBDocumentsPath() stringByAppendingPathComponent:@"Oblivion"];
}

static NSString *LBLogsPath(void) {
    return [LBOblivionPath() stringByAppendingPathComponent:@"Logs"];
}

static BOOL LBEnsureAppDirectories(void) {
    NSFileManager *fm = NSFileManager.defaultManager;
    NSArray<NSString *> *paths = @[
        LBDocumentsPath(),
        LBOblivionPath(),
        [LBOblivionPath() stringByAppendingPathComponent:@"Save"],
        LBLogsPath()
    ];
    BOOL allOK = YES;
    for (NSString *path in paths) {
        NSError *error = nil;
        BOOL isDirectory = NO;
        if (![fm fileExistsAtPath:path isDirectory:&isDirectory] || !isDirectory) {
            if (![fm createDirectoryAtPath:path withIntermediateDirectories:YES attributes:nil error:&error]) {
                allOK = NO;
                NSLog(@"[OblivionStorage] CREATE FAILED path=%@ error=%@", path, error.localizedDescription ?: @"unknown");
            }
        }
    }
    return allOK;
}

static void LBStartupLog(NSString *message) {
    LBEnsureAppDirectories();
    NSLog(@"[OblivionStartup] %@", message);
    NSString *path = [LBLogsPath() stringByAppendingPathComponent:@"oblivion-startup.log"];
    NSString *line = [NSString stringWithFormat:@"%@ %@\n", [NSDate date], message];
    NSData *data = [line dataUsingEncoding:NSUTF8StringEncoding];
    NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:path];
    if (!fh) {
        [[NSFileManager defaultManager] createFileAtPath:path contents:nil attributes:nil];
        fh = [NSFileHandle fileHandleForWritingAtPath:path];
    }
    if (fh) {
        [fh seekToEndOfFile];
        [fh writeData:data];
        [fh synchronizeFile];
        [fh closeFile];
    } else {
        NSLog(@"[OblivionStorage] Cannot open startup log at %@", path);
    }
}

static void LBSetStage(NSString *stage) {
    LBStartupLog([NSString stringWithFormat:@"STAGE: %@", stage]);
    dispatch_async(dispatch_get_main_queue(), ^{
        if (gDebugLabel) gDebugLabel.text = stage;
    });
}

void LBSetStageFromSDL(const char *stage) {
    LBSetStage(stage ? [NSString stringWithUTF8String:stage] : @"SDL STAGE NULL");
}

/* Called by SDL only after its UIKit window has actually been shown. */
void LBUIKitSDLWindowDidShow(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        id appDelegate = UIApplication.sharedApplication.delegate;
        UIWindow *sdlWindow = nil;
        if ([appDelegate respondsToSelector:@selector(window)]) {
            sdlWindow = [appDelegate window];
        }
        if (!sdlWindow) {
            LBStartupLog(@"SDL WINDOW DID SHOW callback: delegate window unavailable");
            return;
        }
        [sdlWindow makeKeyAndVisible];
        [sdlWindow.rootViewController.view setNeedsLayout];
        [sdlWindow.rootViewController.view layoutIfNeeded];
        if (gDebugWindow && gDebugWindow != sdlWindow) {
            gDebugWindow.hidden = YES;
        }
        LBStartupLog(@"SDL WINDOW DID SHOW callback: bootstrap hidden; SDL key");
    });
}

@interface OblivionSceneDelegate : UIResponder <UIWindowSceneDelegate>
@property(nonatomic, strong) UIWindow *window;
@end

@implementation OblivionSceneDelegate
- (void)scene:(UIScene *)scene
 willConnectToSession:(UISceneSession *)session
      options:(UISceneConnectionOptions *)options {
    (void)session;
    (void)options;
    if (![scene isKindOfClass:UIWindowScene.class]) return;

    self.window = [[UIWindow alloc] initWithWindowScene:(UIWindowScene *)scene];
    UIViewController *vc = [UIViewController new];
    vc.view.backgroundColor = [UIColor colorWithRed:0.06 green:0.07 blue:0.09 alpha:1.0];

    UILabel *label = [UILabel new];
    label.numberOfLines = 0;
    label.textAlignment = NSTextAlignmentCenter;
    label.textColor = UIColor.whiteColor;
    label.font = [UIFont monospacedSystemFontOfSize:17 weight:UIFontWeightMedium];
    label.text = @"OBLIVION iOS\nSTARTING";
    label.translatesAutoresizingMaskIntoConstraints = NO;
    [vc.view addSubview:label];
    [NSLayoutConstraint activateConstraints:@[
        [label.centerXAnchor constraintEqualToAnchor:vc.view.centerXAnchor],
        [label.centerYAnchor constraintEqualToAnchor:vc.view.centerYAnchor],
        [label.leadingAnchor constraintGreaterThanOrEqualToAnchor:vc.view.leadingAnchor constant:24],
        [label.trailingAnchor constraintLessThanOrEqualToAnchor:vc.view.trailingAnchor constant:-24]
    ]];

    self.window.rootViewController = vc;
    self.window.backgroundColor = vc.view.backgroundColor;
    [self.window makeKeyAndVisible];
    gDebugWindow = self.window;
    gDebugLabel = label;
    LBSetStage(@"SCENE CONNECTED");
}

- (void)sceneDidBecomeActive:(UIScene *)scene {
    g_sceneActive = 1;
    LBSetStage(@"SCENE ACTIVE");

    /* Keep the bootstrap window available for IOSBridge's folder picker.
     * Once SDL has created its real window, give it the foreground and hide
     * the bootstrap window so it cannot cover the game on scene activation. */
    id appDelegate = UIApplication.sharedApplication.delegate;
    UIWindow *sdlWindow = nil;
    if ([appDelegate respondsToSelector:@selector(window)]) {
        sdlWindow = [appDelegate window];
    }

    if (sdlWindow && sdlWindow.windowScene == scene) {
        [sdlWindow makeKeyAndVisible];
        [sdlWindow.rootViewController.view setNeedsLayout];
        [sdlWindow.rootViewController.view layoutIfNeeded];
        if (gDebugWindow && gDebugWindow != sdlWindow) {
            gDebugWindow.hidden = YES;
        }
        LBStartupLog(@"SCENE ACTIVE: SDL WINDOW RESTORED; BOOTSTRAP HIDDEN");
    } else {
        if (gDebugWindow && gDebugWindow.windowScene == scene) {
            gDebugWindow.hidden = NO;
            [gDebugWindow makeKeyAndVisible];
        }
        LBStartupLog(@"SCENE ACTIVE: SDL WINDOW NOT READY; BOOTSTRAP KEPT");
    }
}

- (void)sceneWillResignActive:(UIScene *)scene {
    (void)scene;
    /* Publish before SDL/UIKit teardown so DXVK stops issuing GPU work. */
    g_sceneActive = 0;
    LBStartupLog(@"SCENE RESIGN ACTIVE");
}

- (void)sceneDidDisconnect:(UIScene *)scene {
    (void)scene;
    LBStartupLog(@"SCENE DISCONNECTED");
    self.window = nil;
}
@end

static volatile bool g_importFinished = false;
static volatile bool g_importSucceeded = false;
static char g_importedGamePath[4096];

static BOOL LBValidGameFolder(NSString *path) {
    NSFileManager *fm = NSFileManager.defaultManager;
    NSString *exe = [path stringByAppendingPathComponent:@"Oblivion.exe"];
    NSString *esm = [path stringByAppendingPathComponent:@"Data/Oblivion.esm"];
    BOOL hasExe = [fm fileExistsAtPath:exe];
    BOOL hasEsm = [fm fileExistsAtPath:esm];
    LBStartupLog([NSString stringWithFormat:@"VALIDATE GAME FOLDER exe=%@ esm=%@",
                  hasExe ? @"YES" : @"NO", hasEsm ? @"YES" : @"NO"]);
    return hasExe && hasEsm;
}

int ios_launcher_main(int argc, char *argv[]) {
    (void)argc;
    (void)argv;
    LBEnsureAppDirectories();
    LBSetStage(@"SDL FORWARDED MAIN ENTERED");

    /* Bring up native Metal independently of the legacy DXVK path. */
    int metalProbeOK = ios_metal_probe_run();
#ifdef LB_METAL_D3D9_EXPERIMENT_AUTORUN
    int metalD3D9SPIRVOK = ios_metal_d3d9_spirv_triangle_test();
    LBStartupLog([NSString stringWithFormat:@"METAL D3D9 SPIRV TEST %@", metalD3D9SPIRVOK ? @"PASS" : @"FAIL"]);
#endif
    LBStartupLog([NSString stringWithFormat:@"NATIVE METAL PROBE %@", metalProbeOK ? @"PASS" : @"FAIL"]);

    g_importFinished = false;
    g_importSucceeded = false;
    g_importedGamePath[0] = '\0';

    /* Reuse the folder copied into the app sandbox on previous launches.
     * The picker is only needed for first launch or when the saved copy is gone. */
    NSString *savedGamePath = [NSUserDefaults.standardUserDefaults stringForKey:@"LBImportedOblivionPath"];
    if (savedGamePath.length > 0 && LBValidGameFolder(savedGamePath)) {
        [savedGamePath getCString:g_importedGamePath
                        maxLength:sizeof(g_importedGamePath)
                         encoding:NSUTF8StringEncoding];
        g_importSucceeded = g_importedGamePath[0] != '\0';
        g_importFinished = g_importSucceeded;
        LBSetStage(@"USING SAVED GAME FOLDER");
        LBStartupLog([NSString stringWithFormat:@"REUSING IMPORTED GAME FOLDER path=%@", savedGamePath]);
    } else {
        LBSetStage(@"PRESENTING GAME FOLDER PICKER");
        ios_present_game_folder_picker(^(const char *path, int success) {
            g_importSucceeded = success && path != NULL;
            if (g_importSucceeded) {
                snprintf(g_importedGamePath, sizeof(g_importedGamePath), "%s", path);
            }
            g_importFinished = true;
            LBSetStage(g_importSucceeded ? @"FOLDER IMPORT SUCCEEDED" : @"FOLDER PICKER CANCELLED/FAILED");
        });

        while (!g_importFinished) {
            @autoreleasepool {
                [[NSRunLoop mainRunLoop] runMode:NSDefaultRunLoopMode
                                     beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
            }
        }
    }

    if (!g_importSucceeded) {
        LBSetStage(@"NO GAME FOLDER: WAITING FOR NEXT LAUNCH");
        return 0;
    }

    NSString *gamePath = [NSString stringWithUTF8String:g_importedGamePath];
    if (!LBValidGameFolder(gamePath)) {
        LBSetStage(@"GAME FOLDER VALIDATION FAILED");
        return 1;
    }

    /* SDL calls ios_launcher_main from its didFinishLaunching delayed selector.
     * When a saved game folder exists, the picker path is skipped and the guest
     * runtime can otherwise enter a blocking Win32 wait before UIKit has
     * completed scene creation. Wait for the real foreground scene first. */
    NSDate *sceneDeadline = [NSDate dateWithTimeIntervalSinceNow:15.0];
    while (!g_sceneActive && [sceneDeadline timeIntervalSinceNow] > 0.0) {
        @autoreleasepool {
            [[NSRunLoop mainRunLoop] runMode:NSDefaultRunLoopMode
                                 beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
        }
    }
    if (!g_sceneActive) {
        LBSetStage(@"WAITING FOR ACTIVE SCENE: RETRY ON NEXT LAUNCH");
        LBStartupLog(@"RUNTIME START DEFERRED: UIKit scene did not become active within 15 seconds");
        return 0;
    }
    LBStartupLog(@"RUNTIME START GATE: foreground scene is active");

    [NSUserDefaults.standardUserDefaults setObject:gamePath forKey:@"LBImportedOblivionPath"];
    [NSUserDefaults.standardUserDefaults synchronize];

    LBEnsureAppDirectories();
    NSString *savePath = [[LBOblivionPath() stringByAppendingPathComponent:@"Save"] copy];
    NSError *saveError = nil;
    BOOL saveOK = [[NSFileManager defaultManager] createDirectoryAtPath:savePath
                                            withIntermediateDirectories:YES
                                                             attributes:nil
                                                                  error:&saveError];
    LBStartupLog([NSString stringWithFormat:@"SAVE DIRECTORY path=%@ ok=%@ error=%@",
                  savePath, saveOK ? @"YES" : @"NO", saveError.localizedDescription ?: @"none"]);

    /* Let the player choose the D3D9 backbuffer mode before guest startup. */
    LBShowLauncherSettings(savePath, gamePath);

    char savePathUtf8[4096] = {0};
    [savePath getCString:savePathUtf8 maxLength:sizeof(savePathUtf8) encoding:NSUTF8StringEncoding];
    char *runtimeArgv[] = {(char *)"Oblivion", g_importedGamePath, savePathUtf8, NULL};

    LBSetStage(@"ENTERING PORTED GAME RUNTIME");
    NSString *runtimeLog = [LBLogsPath() stringByAppendingPathComponent:@"oblivion-runtime.log"];
    FILE *runtimeLogFile = freopen(runtimeLog.fileSystemRepresentation, "a", stderr);
    if (runtimeLogFile) {
        setvbuf(stderr, NULL, _IONBF, 0);
        fprintf(stderr, "\n=== IOS RUNTIME BOOT %s ===\n", [[NSDate date] description].UTF8String);
        fprintf(stderr, "RUNTIME START argc=3\nGAME=%s\nSAVE=%s\n", runtimeArgv[1], runtimeArgv[2]);
        fflush(stderr);
    } else {
        LBStartupLog([NSString stringWithFormat:@"RUNTIME LOG OPEN FAILED path=%@", runtimeLog]);
    }

#if defined(LB_METAL_D3D9_TRACE_FRAMES) && LB_METAL_D3D9_TRACE_FRAMES > 0
    /* Diagnostic-only: bounded trace, written to a fresh dedicated log. */
    char traceRange[32];
    snprintf(traceRange, sizeof(traceRange), "1:%d", LB_METAL_D3D9_TRACE_FRAMES);
    NSString *tracePath = [LBLogsPath() stringByAppendingPathComponent:@"oblivion-d3d9-trace.log"];
    setenv("LB_D3DTRACE_FILE", tracePath.fileSystemRepresentation, 1);
    setenv("LB_D3DTRACE", traceRange, 1);
    fprintf(stderr, "D3D9 TRACE ENABLED frames=%s\n", traceRange);
#elif defined(LB_METAL_D3D9_TRACE_FIRST_120_FRAMES)
    /* Legacy diagnostic mode; prefer LB_METAL_D3D9_TRACE_FRAMES (max 10). */
    setenv("LB_D3DTRACE", "1:120", 1);
    fprintf(stderr, "D3D9 TRACE ENABLED frames=1:120\n");
#endif
    int result = lb_runtime_main(3, runtimeArgv);
    if (runtimeLogFile) fprintf(stderr, "RUNTIME RETURNED: %d\n", result);
    LBSetStage([NSString stringWithFormat:@"RUNTIME RETURNED: %d", result]);
    return result;
}

int main(int argc, char *argv[]) {
    @autoreleasepool {
        BOOL storageOK = LBEnsureAppDirectories();
        LBStartupLog([NSString stringWithFormat:@"PROCESS START; storage bootstrap=%@",
                      storageOK ? @"OK" : @"PARTIAL FAILURE"]);
        LBStartupLog([NSString stringWithFormat:@"APP CONTAINER=%@", NSHomeDirectory()]);
        return SDL_UIKitRunApp(argc, argv, ios_launcher_main);
    }
}
