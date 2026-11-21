# iOS runtime compilation experiment: compile game core separately from launcher.
# This target intentionally excludes DXVK/graphics until platform dependencies are ported.
set(PORT_ROOT "${CMAKE_CURRENT_LIST_DIR}/..")

file(GLOB IOS_GEN_SRC CONFIGURE_DEPENDS "${PORT_ROOT}/gen/*.c")
file(GLOB IOS_RUNTIME_C_SRC CONFIGURE_DEPENDS "${PORT_ROOT}/runtime/*.c")
file(GLOB IOS_RUNTIME_CXX_SRC CONFIGURE_DEPENDS "${PORT_ROOT}/runtime/*.cpp")

add_library(OblivionRuntimeCore STATIC
  ${IOS_GEN_SRC}
  ${IOS_RUNTIME_C_SRC}
  ${IOS_RUNTIME_CXX_SRC}
)

target_include_directories(OblivionRuntimeCore PRIVATE
  "${PORT_ROOT}/runtime"
  "${PORT_ROOT}/gen"
  "${PORT_ROOT}/android/app/jni/sdlinc"
  "${PORT_ROOT}/android/app/jni/dxvk/include/native/directx"
  "${PORT_ROOT}/android/app/jni/dxvk/include/native/windows"
  "${PORT_ROOT}/android/app/jni/dxvk/include/native"
)

target_compile_definitions(OblivionRuntimeCore PRIVATE
  GAME_OBLIVION
  DXVK_NATIVE
  LB_IOS
)

target_compile_options(OblivionRuntimeCore PRIVATE
  -O1
  -fno-strict-aliasing
  -fwrapv
  -fsigned-char
  -Wno-everything
  $<$<COMPILE_LANGUAGE:C>:-std=gnu11>
)

set_target_properties(OblivionRuntimeCore PROPERTIES
  POSITION_INDEPENDENT_CODE ON
)
