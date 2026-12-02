# iOS runtime compilation experiment: compile game core separately from launcher.
# DXVK is built as a static iOS dependency; the launcher supplies MoltenVK and SDL2.
set(PORT_ROOT "${CMAKE_CURRENT_LIST_DIR}/..")

# Override only for isolated experimental builds; production defaults to gen/.
set(OBLIVION_GEN_DIR "${PORT_ROOT}/gen" CACHE PATH "Generated game C sources and headers")
file(GLOB IOS_GEN_SRC CONFIGURE_DEPENDS "${OBLIVION_GEN_DIR}/*.c")
file(GLOB IOS_RUNTIME_C_SRC CONFIGURE_DEPENDS "${PORT_ROOT}/runtime/*.c")
file(GLOB IOS_RUNTIME_CXX_SRC CONFIGURE_DEPENDS "${PORT_ROOT}/runtime/*.cpp")

option(OBLIVION_IOS_CI_STUBS "Use empty generated-game tables for CI compile/link smoke tests" OFF)
option(OBLIVIOS_ENABLE_DIRECTSOUND "Enable the SDL/CoreAudio-backed DirectSound mixer on iOS" ON)
if(OBLIVION_IOS_CI_STUBS AND NOT IOS_GEN_SRC)
  list(APPEND IOS_RUNTIME_C_SRC "${CMAKE_CURRENT_LIST_DIR}/ci_generated_stubs.c")
  message(WARNING "No generated game sources found: CI stubs are enabled. This build is NOT playable.")
endif()

add_library(OblivionRuntimeCore STATIC
  ${IOS_GEN_SRC}
  ${IOS_RUNTIME_C_SRC}
  ${IOS_RUNTIME_CXX_SRC}
)

target_include_directories(OblivionRuntimeCore PRIVATE
  "${PORT_ROOT}/runtime"
  "${OBLIVION_GEN_DIR}"
  "${PORT_ROOT}/android/app/jni/sdlinc")

if(LB_D3D9_BACKEND_DXMT)
  target_include_directories(OblivionRuntimeCore PRIVATE
    "${PORT_ROOT}/third_party/dxmt/include/native/directx"
    "${PORT_ROOT}/third_party/dxmt/include/native/windows"
    "${PORT_ROOT}/third_party/dxmt/include/native")
else()
  target_include_directories(OblivionRuntimeCore PRIVATE
    "${PORT_ROOT}/android/app/jni/dxvk/include/native/directx"
    "${PORT_ROOT}/android/app/jni/dxvk/include/native/windows"
    "${PORT_ROOT}/android/app/jni/dxvk/include/native")
endif()

target_compile_definitions(OblivionRuntimeCore PRIVATE
  GAME_OBLIVION
  LB_IOS)
if(NOT LB_D3D9_BACKEND_DXMT)
  target_compile_definitions(OblivionRuntimeCore PRIVATE DXVK_NATIVE)
else()
  target_compile_definitions(OblivionRuntimeCore PRIVATE LB_D3D9_BACKEND_DXMT=1)
endif()
if(OBLIVIOS_ENABLE_DIRECTSOUND)
  target_compile_definitions(OblivionRuntimeCore PRIVATE OBLIVIOS_ENABLE_DIRECTSOUND=1)
endif()

target_compile_options(OblivionRuntimeCore PRIVATE
  -O1
  -fno-strict-aliasing
  -fwrapv
  -fsigned-char
  -Wno-everything
  $<$<COMPILE_LANGUAGE:C>:-std=gnu11>
)

if(LB_D3D9_BACKEND_DXMT)
  if(NOT DEFINED DXMT_LIBRARY OR NOT EXISTS "${DXMT_LIBRARY}")
    message(FATAL_ERROR "LB_D3D9_BACKEND_DXMT requires a built DXMT_LIBRARY; run tools/build-dxmt-ios-windows.ps1 first")
  endif()
  add_library(dxmt_d3d9_metal STATIC IMPORTED GLOBAL)
  set_target_properties(dxmt_d3d9_metal PROPERTIES IMPORTED_LOCATION "${DXMT_LIBRARY}")
  target_link_libraries(OblivionRuntimeCore PRIVATE SDL2-static dxmt_d3d9_metal)
  message(STATUS "Native DXMT D3D9 -> Metal backend ENABLED: ${DXMT_LIBRARY}")
else()
  add_subdirectory("${PORT_ROOT}/android/app/jni/dxvk" "${CMAKE_BINARY_DIR}/dxvk")
  target_link_libraries(OblivionRuntimeCore PRIVATE SDL2-static dxvk_d3d9)
endif()

set_target_properties(OblivionRuntimeCore PROPERTIES
  POSITION_INDEPENDENT_CODE ON
)
