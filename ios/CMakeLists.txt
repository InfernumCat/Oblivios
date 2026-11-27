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
  native/LBMetalProbe.mm
)
target_include_directories(OblivionLauncher PRIVATE
  "${SDL_ROOT}/include"
  "${SDL_ROOT}/include/SDL2"
  "${CMAKE_CURRENT_LIST_DIR}"
)
# MoltenVK is built as an XCFramework by the CI dependency job and downloaded
# before this project is configured. SDL's UIKit Vulkan backend resolves the
# statically linked loader through RTLD_DEFAULT, so force-load the archive.
set(MVK_PACKAGE_DIR "${CMAKE_CURRENT_LIST_DIR}/../third_party/MoltenVK/Package/Release/MoltenVK")
set(MVK_XCFWK "${MVK_PACKAGE_DIR}/static/MoltenVK.xcframework")
if(CMAKE_OSX_SYSROOT MATCHES "iphonesimulator")
  file(GLOB MVK_PLATFORM_SLICES LIST_DIRECTORIES TRUE "${MVK_XCFWK}/*-simulator")
else()
  file(GLOB MVK_PLATFORM_SLICES LIST_DIRECTORIES TRUE "${MVK_XCFWK}/ios-arm64")
endif()
list(LENGTH MVK_PLATFORM_SLICES MVK_SLICE_COUNT)
if(NOT MVK_SLICE_COUNT EQUAL 1)
  message(FATAL_ERROR "Expected one MoltenVK XCFramework slice for ${CMAKE_OSX_SYSROOT}, found ${MVK_SLICE_COUNT}: ${MVK_PLATFORM_SLICES}")
endif()
list(GET MVK_PLATFORM_SLICES 0 MVK_PLATFORM_SLICE)
set(MVK_STATIC_LIBRARY "${MVK_PLATFORM_SLICE}/libMoltenVK.a")
if(NOT EXISTS "${MVK_STATIC_LIBRARY}")
  message(FATAL_ERROR "Missing MoltenVK archive in ${MVK_PLATFORM_SLICE}: ${MVK_STATIC_LIBRARY}. Build/download the MoltenVK XCFramework first.")
endif()
if(NOT EXISTS "${MVK_PACKAGE_DIR}/include")
  message(FATAL_ERROR "Missing MoltenVK headers in ${MVK_PACKAGE_DIR}/include")
endif()
# DXVK consumes Vulkan declarations; Vulkan entry points are force-loaded from MoltenVK below.
add_library(MoltenVKHeaders INTERFACE)
target_include_directories(MoltenVKHeaders INTERFACE "${MVK_PACKAGE_DIR}/include")
target_include_directories(OblivionLauncher PRIVATE "${MVK_PACKAGE_DIR}/include")
target_link_options(OblivionLauncher PRIVATE "-Wl,-force_load,${MVK_STATIC_LIBRARY}")
target_link_libraries(OblivionLauncher PRIVATE SDL2-static
  "-framework UIKit"
  "-framework Foundation"
  "-framework UniformTypeIdentifiers"
  "-framework Metal"
  "-framework QuartzCore"
  "-framework CoreGraphics"
  "-framework IOSurface"
  c++
)
set_target_properties(OblivionLauncher PROPERTIES
  MACOSX_BUNDLE TRUE
  MACOSX_BUNDLE_GUI_IDENTIFIER "com.oblivion.port"
  MACOSX_BUNDLE_BUNDLE_NAME "Oblivion"
  MACOSX_BUNDLE_INFO_PLIST "${CMAKE_CURRENT_LIST_DIR}/Info.plist"
  XCODE_ATTRIBUTE_TARGETED_DEVICE_FAMILY "1,2"
  XCODE_ATTRIBUTE_CODE_SIGNING_ALLOWED "NO"
  XCODE_ATTRIBUTE_PRODUCT_BUNDLE_IDENTIFIER "com.oblivion.port"
)

include("${CMAKE_CURRENT_LIST_DIR}/RuntimeCore.cmake")
target_link_libraries(OblivionLauncher PRIVATE OblivionRuntimeCore)
