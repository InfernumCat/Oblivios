#import <UIKit/UIKit.h>
#define SDL_MAIN_HANDLED
#include <SDL_main.h>
#include <stdbool.h>
#include <stdio.h>
#include <string.h>
#include "IOSBridge.h"



static volatile bool g_importFinished = false;
static volatile bool g_importSucceeded = false;
static char g_importedGamePath[4096];

/* Runs inside SDL's UIKit delegate while SDL's iOS event pump is enabled. */
int ios_launcher_main(int argc, char *argv[]) {
    (void)argc;
    (void)argv;
    g_importFinished = false;
    g_importSucceeded = false;
    g_importedGamePath[0] = '\0';

    ios_present_game_folder_picker(^(const char *path, int success) {
        g_importSucceeded = success && path != NULL;
        if (g_importSucceeded) {
            snprintf(g_importedGamePath, sizeof g_importedGamePath, "%s", path);
        }
        g_importFinished = true;
    });

    /* Keep UIKit's main run loop alive while the asynchronous picker is open.
       Do not block with a semaphore: picker completion is main-thread based. */
    while (!g_importFinished) {
        @autoreleasepool {
            [[NSRunLoop mainRunLoop] runMode:NSDefaultRunLoopMode
                                 beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
        }
    }

    if (!g_importSucceeded) {
        NSLog(@"Oblivion folder import cancelled or failed; launcher exits.");
        return 0;
    }

    NSString *savePath = [NSHomeDirectory() stringByAppendingPathComponent:@"Documents/Oblivion/Save"];
    [[NSFileManager defaultManager] createDirectoryAtPath:savePath
                             withIntermediateDirectories:YES
                                              attributes:nil
                                                   error:nil];
    char savePathUtf8[4096];
    [savePath getCString:savePathUtf8 maxLength:sizeof savePathUtf8 encoding:NSUTF8StringEncoding];
    char *runtimeArgv[] = { (char *)"Oblivion", g_importedGamePath, savePathUtf8, NULL };
#ifdef LB_IOS_LAUNCHER_ONLY
    NSLog(@"Game folder imported at %@. Runtime is not linked in this launcher-only build.", [NSString stringWithUTF8String:runtimeArgv[1]]);
    return 0;
#else
    return lb_runtime_main(3, runtimeArgv);
#endif
}

int main(int argc, char *argv[]) {
    @autoreleasepool {
        return SDL_UIKitRunApp(argc, argv, ios_launcher_main);
    }
}

[executed on device: пекарня (258fb288-5ab2-483c-915f-98c438d98744)]