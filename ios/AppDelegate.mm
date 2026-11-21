#import <UIKit/UIKit.h>
#import <stdio.h>
#import "AppDelegate.h"
#import "IOSBridge.h"

extern int lb_runtime_main(int argc, char **argv);

@implementation LBAppDelegate
- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    UIViewController *root = [UIViewController new];
    root.view.backgroundColor = UIColor.blackColor;
    UILabel *label = [[UILabel alloc] initWithFrame:CGRectZero];
    label.text = @"Select the Oblivion game folder";
    label.textColor = UIColor.whiteColor;
    label.textAlignment = NSTextAlignmentCenter;
    label.translatesAutoresizingMaskIntoConstraints = NO;
    [root.view addSubview:label];
    [NSLayoutConstraint activateConstraints:@[
        [label.centerXAnchor constraintEqualToAnchor:root.view.centerXAnchor],
        [label.centerYAnchor constraintEqualToAnchor:root.view.centerYAnchor]
    ]];
    self.window.rootViewController = root;
    [self.window makeKeyAndVisible];
    ios_present_game_folder_picker(^(const char *copiedPath, int success) {
        if (!success || !copiedPath) {
            label.text = @"Folder import cancelled or failed. Restart to try again.";
            return;
        }
        const char *savePath = ios_default_save_path();
        char game[4096], save[4096];
        snprintf(game, sizeof game, "%s", copiedPath);
        snprintf(save, sizeof save, "%s", savePath);
        char *argv[] = { (char *)"Oblivion", game, save, nullptr };
        lb_runtime_main(3, argv);
    });
    return YES;
}
@end
