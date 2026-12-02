#pragma once
#ifdef __OBJC__
typedef void (^ios_game_folder_callback)(const char *copied_path, int success);
#else
typedef void (*ios_game_folder_callback)(const char *copied_path, int success);
#endif
#ifdef __cplusplus
extern "C" {
#endif
void ios_present_game_folder_picker(ios_game_folder_callback callback);
const char *ios_default_game_path(void);
const char *ios_default_save_path(void);
void ios_haptic_impact(int strength); /* 0=light, 1=medium, 2=heavy */
#ifdef __cplusplus
}
#endif
