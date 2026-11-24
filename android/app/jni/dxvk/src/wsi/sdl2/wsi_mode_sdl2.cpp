#include "../wsi_mode.h"

#include "wsi_helpers_sdl2.h"

#include <wsi/native_wsi.h>

#include "../../util/util_string.h"
#include "../../util/log/log.h"

namespace dxvk::wsi {

  static inline uint32_t roundToNextPow2(uint32_t num) {
    if (num-- == 0)
      return 0;

    num |= num >> 1; num |= num >> 2;
    num |= num >> 4; num |= num >> 8;
    num |= num >> 16;

    return ++num;
  }


  static inline void convertMode(const SDL_DisplayMode& mode, WsiMode* pMode) {
    pMode->width          = uint32_t(mode.w);
    pMode->height         = uint32_t(mode.h);
    pMode->refreshRate    = WsiRational{ uint32_t(mode.refresh_rate) * 1000, 1000 }; 
    // BPP should always be a power of two
    // to match Windows behaviour of including padding.
    pMode->bitsPerPixel   = roundToNextPow2(SDL_BITSPERPIXEL(mode.format));
    pMode->interlaced     = false;
  }


  bool getDisplayMode(
          HMONITOR         hMonitor,
          uint32_t         ModeNumber,
          WsiMode*         pMode) {
    const int32_t displayId    = fromHmonitor(hMonitor);

    if (!isDisplayValid(displayId))
      return false;

    SDL_DisplayMode mode = { };
    if (SDL_GetDisplayMode(displayId, ModeNumber, &mode) != 0)
      return false;

    convertMode(mode, pMode);

    return true;
  }


  bool getCurrentDisplayMode(
          HMONITOR         hMonitor,
          WsiMode*         pMode) {
    const int32_t displayId = fromHmonitor(hMonitor);

    if (!isDisplayValid(displayId))
      return false;

    SDL_DisplayMode mode = { };
    int modeResult = SDL_GetCurrentDisplayMode(displayId, &mode);
    Logger::info(str::format("iOS display mode current result=", modeResult,
      " size=", mode.w, "x", mode.h, " refresh=", mode.refresh_rate));

    /* UIKit may report a zero-sized current mode during app startup. */
    if (modeResult != 0 || mode.w <= 0 || mode.h <= 0) {
      SDL_DisplayMode desktop = { };
      int desktopResult = SDL_GetDesktopDisplayMode(displayId, &desktop);
      Logger::info(str::format("iOS display mode desktop result=", desktopResult,
        " size=", desktop.w, "x", desktop.h, " refresh=", desktop.refresh_rate));
      if (desktopResult == 0 && desktop.w > 0 && desktop.h > 0) {
        mode = desktop;
      } else {
        SDL_Rect bounds = { };
        if (SDL_GetDisplayBounds(displayId, &bounds) == 0 && bounds.w > 0 && bounds.h > 0) {
          mode.w = bounds.w;
          mode.h = bounds.h;
          mode.refresh_rate = 60;
          mode.format = SDL_PIXELFORMAT_RGB888;
          Logger::info(str::format("iOS display bounds fallback=", mode.w, "x", mode.h));
        } else {
          Logger::err(str::format("iOS display mode unavailable: ", SDL_GetError()));
          return false;
        }
      }
    }

    convertMode(mode, pMode);
    Logger::info(str::format("iOS display mode selected=", pMode->width, "x", pMode->height,
      " refresh=", pMode->refreshRate.numerator, "/", pMode->refreshRate.denominator));
    return true;
  }


  bool getDesktopDisplayMode(
          HMONITOR         hMonitor,
          WsiMode*         pMode) {
    const int32_t displayId    = fromHmonitor(hMonitor);

    if (!isDisplayValid(displayId))
      return false;

    SDL_DisplayMode mode = { };
    if (SDL_GetDesktopDisplayMode(displayId, &mode) != 0) {
      Logger::err(str::format("SDL_GetCurrentDisplayMode: ", SDL_GetError()));
      return false;
    }

    convertMode(mode, pMode);

    return true;
  }
  
}
