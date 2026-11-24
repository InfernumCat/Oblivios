#include "../wsi_presenter.h"

#include <SDL2/SDL.h>
#include <SDL2/SDL_vulkan.h>

#include <wsi/native_wsi.h>

#include "wsi_native_surface.h"

#ifdef __ANDROID__
// VK_KHR_android_surface by hand: the NDK's vulkan_android.h is newer than
// dxvk's Vulkan headers.
namespace {
  struct AndroidSurfaceCreateInfo {
    VkStructureType sType;
    const void*     pNext;
    VkFlags         flags;
    void*           window;
  };
  typedef VkResult (VKAPI_PTR *PFN_CreateAndroidSurface)(
    VkInstance, const AndroidSurfaceCreateInfo*, const VkAllocationCallbacks*, VkSurfaceKHR*);
}
#endif

namespace dxvk::wsi {

  VkResult createSurface(
          HWND                hWindow,
    const Rc<vk::InstanceFn>& vki,
          VkSurfaceKHR*       pSurface) {
#ifdef __ANDROID__
    NativeSurface ns;
    if (nativeSurface(hWindow, &ns)) {
      auto create = reinterpret_cast<PFN_CreateAndroidSurface>(
        vki->sym("vkCreateAndroidSurfaceKHR"));
      if (!create)
        return VK_ERROR_EXTENSION_NOT_PRESENT;
      AndroidSurfaceCreateInfo info = { VkStructureType(1000008000), nullptr, 0, ns.window };
      return create(vki->instance(), &info, nullptr, pSurface);
    }
#endif
    SDL_Window* window = fromHwnd(hWindow);
    fprintf(stderr, "iOS WSI: createSurface hwnd=%p window=%p\n", hWindow, window);
    if (!window) {
      fprintf(stderr, "iOS WSI: SDL window null\n");
      return VK_ERROR_SURFACE_LOST_KHR;
    }
    VkResult result = SDL_Vulkan_CreateSurface(window, vki->instance(), pSurface)
      ? VK_SUCCESS : VK_ERROR_INITIALIZATION_FAILED;
    fprintf(stderr, "iOS WSI: SDL_Vulkan_CreateSurface result=%d surface=%p\n", result, *pSurface);
    if (result != VK_SUCCESS)
      fprintf(stderr, "iOS WSI SDL error: %s\n", SDL_GetError());
    return result;
  }

}