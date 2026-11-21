cmake_minimum_required(VERSION 3.24)
project(Oblivion_iOS_Launcher LANGUAGES C CXX OBJC OBJCXX)

if(NOT CMAKE_SYSTEM_NAME STREQUAL "iOS")
  message(FATAL_ERROR "This CMake project must be configured with an iOS toolchain (e.g. Xcode generator).")
endif()

set(CMAKE_C_STANDARD 11)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_OBJC_STANDARD 11)
set(CMAKE_OBJCXX_STANDARD 17)

set(SDL_ROOT "${CMAKE_CURRENT_LIST_DIR}/../android/app/jni/SDL2")
set(SDL_SHARED OFF CACHE BOOL "" FORCE)
set(SDL_STATIC ON CACHE BOOL "" FORCE)
set(SDL_TEST OFF CACHE BOOL "" FORCE)
set(SDL2_DISABLE_SDL2MAIN ON CACHE BOOL "" FORCE)
# SDL's UIKit backend provides VK_EXT_metal_surface through CAMetalLayer.
# Keep this enabled explicitly so the iOS target exposes SDL_Vulkan_* APIs.
set(SDL_VULKAN ON CACHE BOOL "Enable Vulkan surface support through MoltenVK" FORCE)
add_subdirectory("${SDL_ROOT}" "${CMAKE_BINARY_DIR}/SDL2")

add_executable(OblivionLauncher MACOSX_BUNDLE
  main.m
  IOSBridge.mm
)
target_include_directories(OblivionLauncher PRIVATE
  "${SDL_ROOT}/include"
  "${SDL_ROOT}/include/SDL2"
  "${CMAKE_CURRENT_LIST_DIR}"
)
target_compile_definitions(OblivionLauncher PRIVATE LB_IOS_LAUNCHER_ONLY=1)
target_link_libraries(OblivionLauncher PRIVATE SDL2-static
  "-framework UIKit"
  "-framework Foundation"
  "-framework UniformTypeIdentifiers"
)
set_target_properties(OblivionLauncher PROPERTIES
  MACOSX_BUNDLE TRUE
  MACOSX_BUNDLE_GUI_IDENTIFIER "com.oblivion.port"
  MACOSX_BUNDLE_BUNDLE_NAME "Oblivion"
  MACOSX_BUNDLE_INFO_PLIST "${CMAKE_CURRENT_LIST_DIR}/Info.plist"
  XCODE_ATTRIBUTE_TARGETED_DEVICE_FAMILY "1,2"
  XCODE_ATTRIBUTE_CODE_SIGNING_ALLOWED "NO"
)

include("${CMAKE_CURRENT_LIST_DIR}/RuntimeCore.cmake")
