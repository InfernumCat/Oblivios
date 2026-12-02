cmake_minimum_required(VERSION 3.24)
project(Oblivion_iOS_Launcher LANGUAGES C CXX OBJC OBJCXX)

# Shared project root is needed before RuntimeCore.cmake is included (license staging below).
get_filename_component(PORT_ROOT "${CMAKE_CURRENT_LIST_DIR}/.." ABSOLUTE)

if(NOT CMAKE_SYSTEM_NAME STREQUAL "iOS")
  message(FATAL_ERROR "This CMake project must be configured with an iOS toolchain (e.g. Xcode generator).")
endif()

set(CMAKE_C_STANDARD 11)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_OBJC_STANDARD 11)
set(CMAKE_OBJCXX_STANDARD 17)

option(LB_D3D9_BACKEND_DXMT "Use Madeira DXMT's native D3D9 -> Metal backend (no Vulkan/MoltenVK)" OFF)
option(LB_D3D9_BACKEND_METAL "Route the guest D3D9 COM bridge to the experimental local Metal prototype" OFF)
if(LB_D3D9_BACKEND_DXMT AND LB_D3D9_BACKEND_METAL)
  message(FATAL_ERROR "Select either the DXMT production backend or the experimental Metal prototype, not both")
endif()

set(SDL_ROOT "${CMAKE_CURRENT_LIST_DIR}/../android/app/jni/SDL2")
set(SDL_SHARED OFF CACHE BOOL "" FORCE)
set(SDL_STATIC ON CACHE BOOL "" FORCE)
set(SDL_TEST OFF CACHE BOOL "" FORCE)
set(SDL2_DISABLE_SDL2MAIN ON CACHE BOOL "" FORCE)
# DXMT binds its native Metal device directly to SDL's CAMetalLayer. In that
# configuration SDL must expose SDL_Metal_* and must not create Vulkan surfaces.
if(LB_D3D9_BACKEND_DXMT OR LB_D3D9_BACKEND_METAL)
  set(SDL_VULKAN OFF CACHE BOOL "" FORCE)
  set(SDL_METAL ON CACHE BOOL "" FORCE)
else()
  set(SDL_VULKAN ON CACHE BOOL "Enable Vulkan surface support through MoltenVK" FORCE)
  set(SDL_METAL OFF CACHE BOOL "" FORCE)
endif()
add_subdirectory("${SDL_ROOT}" "${CMAKE_BINARY_DIR}/SDL2")

set(OBLIVIOS_APP_SOURCES
  main.m
  LauncherSettings.mm
  IOSBridge.mm
  native/LBMetalProbe.mm
)
if(LB_D3D9_BACKEND_DXMT)
  list(APPEND OBLIVIOS_APP_SOURCES native/dxmt/DXMTMetalView.mm)
else()
  list(APPEND OBLIVIOS_APP_SOURCES
    native/metal_d3d9/LBMetalD3D9Experiment.mm
    native/metal_d3d9/LBMetalD3D9SPIRVExperiment.mm
    native/metal_d3d9/LBMetalD3D9Backend.mm)
endif()
add_executable(OblivionLauncher MACOSX_BUNDLE ${OBLIVIOS_APP_SOURCES})

# Preserve all notices for the GPL Madeira integration, LGPL D3D9 frontend,
# AIR helper IR and statically linked LLVM components in the distributed IPA.
if(LB_D3D9_BACKEND_DXMT)
  set(DXMT_LICENSE_SOURCE_FILES
    "${PORT_ROOT}/third_party/dxmt/LICENSE"
    "${PORT_ROOT}/third_party/dxmt/LICENSE-MADEIRA.md"
    "${PORT_ROOT}/third_party/dxmt/COPYING.GPL-3.0"
    "${PORT_ROOT}/third_party/dxmt/COPYING.LIB"
    "${PORT_ROOT}/third_party/dxmt/ios/air-helpers/LICENSE-PLAYPORT.txt"
    "${PORT_ROOT}/third_party/dxmt/src/util/dxvk.LICENSE"
    "${PORT_ROOT}/third_party/dxmt/include/native/directx/COPYING.MinGW-w64.txt"
    "${PORT_ROOT}/third_party/dxmt/external/nvapi/License.txt"
    "${PORT_ROOT}/third_party/llvm-project/llvm/LICENSE.TXT")
  set(DXMT_LICENSE_BUNDLE_FILES)
  set(DXMT_LICENSE_BUNDLE_DIR "${CMAKE_CURRENT_BINARY_DIR}/dxmt-third-party-licenses")
  file(MAKE_DIRECTORY "${DXMT_LICENSE_BUNDLE_DIR}")
  foreach(license_file IN LISTS DXMT_LICENSE_SOURCE_FILES)
    if(NOT EXISTS "${license_file}")
      message(FATAL_ERROR "Missing required third-party license notice: ${license_file}")
    endif()
    get_filename_component(license_name "${license_file}" NAME)
    set(license_copy "${DXMT_LICENSE_BUNDLE_DIR}/${license_name}")
    configure_file("${license_file}" "${license_copy}" COPYONLY)
    list(APPEND DXMT_LICENSE_BUNDLE_FILES "${license_copy}")
  endforeach()
  target_sources(OblivionLauncher PRIVATE ${DXMT_LICENSE_BUNDLE_FILES})
  set_source_files_properties(${DXMT_LICENSE_BUNDLE_FILES}
    PROPERTIES MACOSX_PACKAGE_LOCATION "ThirdPartyLicenses/DXMT")
endif()
target_include_directories(OblivionLauncher PRIVATE
  "${SDL_ROOT}/include"
  "${SDL_ROOT}/include/SDL2"
  "${CMAKE_CURRENT_LIST_DIR}"
)
if(NOT LB_D3D9_BACKEND_DXMT)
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
endif()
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
if(LB_D3D9_BACKEND_DXMT)
  target_link_libraries(OblivionLauncher PRIVATE
    "-framework CoreVideo"
    "-framework MetalFX")
endif()
if(LB_D3D9_BACKEND_DXMT)
  target_link_libraries(OblivionLauncher PRIVATE
    "-framework CoreVideo"
    "-framework MetalFX"
    sqlite3)
endif()
set_target_properties(OblivionLauncher PROPERTIES
  MACOSX_BUNDLE TRUE
  MACOSX_BUNDLE_GUI_IDENTIFIER "com.oblivion.port"
  MACOSX_BUNDLE_BUNDLE_NAME "Oblivios"
  MACOSX_BUNDLE_INFO_PLIST "${CMAKE_CURRENT_LIST_DIR}/Info.plist"
  XCODE_ATTRIBUTE_TARGETED_DEVICE_FAMILY "1,2"
  XCODE_ATTRIBUTE_CODE_SIGNING_ALLOWED "NO"
  XCODE_ATTRIBUTE_PRODUCT_BUNDLE_IDENTIFIER "com.oblivion.port"
)

include("${CMAKE_CURRENT_LIST_DIR}/RuntimeCore.cmake")
target_link_libraries(OblivionLauncher PRIVATE OblivionRuntimeCore)

# Compile UIKit settings and isolated Metal experiments under ARC.
set_source_files_properties(
  LauncherSettings.mm
  native/dxmt/DXMTMetalView.mm
  native/metal_d3d9/LBMetalD3D9Experiment.mm
  native/metal_d3d9/LBMetalD3D9SPIRVExperiment.mm
  native/metal_d3d9/LBMetalD3D9Backend.mm
  PROPERTIES COMPILE_FLAGS "-fobjc-arc")

option(LB_METAL_D3D9_EXPERIMENT_AUTORUN "Run the isolated D3D9-to-Metal SPIR-V smoke test at app startup" OFF)
if(LB_D3D9_BACKEND_DXMT AND LB_METAL_D3D9_EXPERIMENT_AUTORUN)
  message(FATAL_ERROR "The experimental local Metal smoke test is excluded from the DXMT production build")
endif()
if(LB_METAL_D3D9_EXPERIMENT_AUTORUN)
  target_compile_definitions(OblivionLauncher PRIVATE LB_METAL_D3D9_EXPERIMENT_AUTORUN=1)
endif()

set(LB_METAL_D3D9_TRACE_FRAMES "0" CACHE STRING "Capture D3D9 calls for the first N presented frames (0=off, max=10)")
if(NOT LB_METAL_D3D9_TRACE_FRAMES MATCHES "^[0-9]+$" OR LB_METAL_D3D9_TRACE_FRAMES GREATER 10)
  message(FATAL_ERROR "LB_METAL_D3D9_TRACE_FRAMES must be an integer from 0 to 10")
endif()
if(LB_METAL_D3D9_TRACE_FRAMES GREATER 0)
  target_compile_definitions(OblivionLauncher PRIVATE LB_METAL_D3D9_TRACE_FRAMES=${LB_METAL_D3D9_TRACE_FRAMES})
endif()

option(LB_METAL_D3D9_TRACE_FIRST_120_FRAMES "Capture D3D9 calls for the first 120 presented frames (legacy diagnostic build only)" OFF)
if(LB_METAL_D3D9_TRACE_FIRST_120_FRAMES)
  target_compile_definitions(OblivionLauncher PRIVATE LB_METAL_D3D9_TRACE_FIRST_120_FRAMES=1)
endif()

target_include_directories(OblivionLauncher PRIVATE "../runtime")
if(LB_D3D9_BACKEND_DXMT)
  target_include_directories(OblivionLauncher PRIVATE
    "../third_party/dxmt/include/native/directx"
    "../third_party/dxmt/include/native/windows"
    "../third_party/dxmt/include/native")
else()
  target_include_directories(OblivionLauncher PRIVATE
    "../android/app/jni/dxvk/include/native/directx"
    "../android/app/jni/dxvk/include/native/windows"
    "../android/app/jni/dxvk/include/native")
endif()
if(LB_D3D9_BACKEND_METAL)
  target_compile_definitions(OblivionRuntimeCore PRIVATE LB_D3D9_BACKEND_METAL=1)
  message(STATUS "Experimental local Metal prototype ENABLED")
endif()
