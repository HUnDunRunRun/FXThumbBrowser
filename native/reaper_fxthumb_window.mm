// Minimal REAPER extension for macOS: give the FX Thumb Browser window
// FullScreenAuxiliary / CanJoinAllSpaces behavior so it can be shown above
// REAPER's native fullscreen Space without triggering Space switches.
#import <AppKit/AppKit.h>
#include <cstring>

#define REAPER_PLUGIN_VERSION 0x20E

typedef struct reaper_plugin_info_t {
  int caller_version;
  void *hwnd_main;
  int (*Register)(const char *name, void *infostruct);
  void *(*GetFunc)(const char *name);
} reaper_plugin_info_t;

static int set_window_behavior(const char *title, int enabled) {
  if (!title || !title[0]) return 0;
  @autoreleasepool {
    NSString *wanted = [NSString stringWithUTF8String:title];
    for (NSWindow *window in [[NSApplication sharedApplication] windows]) {
      NSString *current = [window title];
      if (!current || ![current isEqualToString:wanted]) continue;
      NSWindowCollectionBehavior behavior = [window collectionBehavior];
      if (enabled) {
        behavior |= NSWindowCollectionBehaviorCanJoinAllSpaces;
        behavior |= NSWindowCollectionBehaviorFullScreenAuxiliary;
        [window setCollectionBehavior:behavior];
        [window setLevel:NSFloatingWindowLevel];
        [window setHidesOnDeactivate:NO];
        [window orderFrontRegardless];
      } else {
        behavior &= ~NSWindowCollectionBehaviorCanJoinAllSpaces;
        behavior &= ~NSWindowCollectionBehaviorFullScreenAuxiliary;
        [window setCollectionBehavior:behavior];
        [window setLevel:1];
      }
      return 1;
    }
  }
  return 0;
}

static const char kApiDef[] =
    "int\0char*,int\0title,enabled\0"
    "On macOS, enable or disable fullscreen-auxiliary floating behavior for a window by title.";

extern "C" __attribute__((visibility("default"))) int ReaperPluginEntry(
    void *hInstance, reaper_plugin_info_t *rec) {
  (void)hInstance;
  if (rec && rec->Register) {
    rec->Register("API_FXThumb_SetWindowBehavior", (void *)set_window_behavior);
    rec->Register("APIdef_FXThumb_SetWindowBehavior", (void *)kApiDef);
    return 1;
  }
  return 0;
}
