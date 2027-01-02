# What the PS Vita needs beside the engine: VitaGX for rhi/gxm/, or with DGMS_GXM=OFF vitaGL (with tools/vita/gl.patch, as LOVE's version has it, and
# then vita/gl.patch); the shader compiler of VitaGX in place of Sony's; and the file that the console starts.
set(VITAGX_DIR "" CACHE PATH "checkout of VitaGX")
set(VITAGX_COMMIT "44a10c847cbc2d04a3c518852f4972e636547d25") # the one of tools/vita/engine.sh: vgx/shaders.bin belongs to it
if(NOT EXISTS ${VITAGX_DIR}/include/vgx.h)
  message(FATAL_ERROR "VITAGX_DIR has to be there, see docs/native.md")
endif()

set(V ${VITAGX_DIR}/tools/vcg)
set(G ${VITAGX_DIR}/tools/gxptool)
add_library(vcg STATIC ${V}/libvcg.c ${V}/pp.c ${V}/parse.c ${V}/gen.c ${G}/mem.c ${G}/gxp.c ${G}/usse.c ${G}/gxptext.c ${G}/shortform.c)
target_include_directories(vcg PUBLIC ${V})
target_compile_options(vcg PRIVATE -O2 -std=gnu11 -w)
target_sources(dgms PRIVATE vita/vita.cpp ${SHARED_DIR}/keyboard.cpp)

if(DGMS_GXM)
  include(${VITAGX_DIR}/cmake/EmbedBinary.cmake)
  foreach(CLEAR vgx_clear_v vgx_clear_f)
    embed_binary(${VITAGX_DIR}/shaders/${CLEAR}.gxp ${CLEAR}_gxp ${CMAKE_CURRENT_BINARY_DIR}/${CLEAR}_gxp.c)
    list(APPEND CLEARS ${CMAKE_CURRENT_BINARY_DIR}/${CLEAR}_gxp.c)
  endforeach()
  set(S ${VITAGX_DIR}/src/vgx_)
  add_library(vgx STATIC ${S}core.c ${S}mem.c ${S}program.c ${S}texture.c ${S}draw.c ${S}profile.c ${CLEARS})
  target_include_directories(vgx PUBLIC ${VITAGX_DIR}/include ${VITAGX_DIR}/src)
  target_compile_options(vgx PRIVATE -w -O2 -std=gnu11)
  target_compile_definitions(dgms PRIVATE DGMS_GXM)

  # The shaders, and what turns LOVE's into Cg, are those of tools/vita/vgx/
  target_include_directories(dgms_rhi PRIVATE vita/compat ${SHARED_DIR})
  target_sources(dgms_rhi PRIVATE ${SHARED_DIR}/vgx/translate.cpp ${SHARED_DIR}/vgx/compiled.cpp)
  set(SHADERS ${SHARED_DIR}/vgx/shaders.bin) # made by vgx/shaders.py; without it the console compiles all
  set(KNOWS "VITAGX_COMMIT=\"${VITAGX_COMMIT}\"" "FOLDER=\"ux0:data/dgms-native/vgx\"")
  if(EXISTS ${SHADERS})
    list(APPEND KNOWS "SHADERS_FILE=\"${SHADERS}\"")
    set_property(SOURCE ${SHARED_DIR}/vgx/compiled.cpp TARGET_DIRECTORY dgms_rhi PROPERTY OBJECT_DEPENDS ${SHADERS})
  endif()
  set_property(SOURCE ${SHARED_DIR}/vgx/compiled.cpp TARGET_DIRECTORY dgms_rhi PROPERTY COMPILE_DEFINITIONS ${KNOWS})
  target_link_libraries(dgms_rhi PRIVATE vgx vcg)
  target_link_libraries(dgms PRIVATE vgx)
  target_link_options(dgms PRIVATE -Wl,--wrap=sceGxmPadHeartbeat -Wl,--wrap=_exit)
else()
  set(VITAGL_DIR "" CACHE PATH "checkout of vitaGL with both patches")

  file(GLOB GL ${VITAGL_DIR}/source/*.c ${VITAGL_DIR}/source/*.cpp ${VITAGL_DIR}/source/utils/*.c ${VITAGL_DIR}/source/utils/*.cpp
    ${VITAGL_DIR}/source/utils/preprocessor/*.c ${VITAGL_DIR}/source/utils/preprocessor/*.cpp)
  if(NOT GL)
    message(FATAL_ERROR "VITAGL_DIR has to be there, see docs/native.md")
  endif()
  add_library(vitagl STATIC ${GL})
  target_include_directories(vitagl PUBLIC ${VITAGL_DIR}/source)
  target_compile_definitions(vitagl PRIVATE SKIP_ERROR_HANDLING HAVE_SHARK_LOG HAVE_SHADER_CACHE SKIP_SPLASHSCREEN VGL_GIT_HASH="a226645")
  target_compile_options(vitagl PRIVATE -w -O3 -ffast-math -mtune=cortex-a9 -mfpu=neon -mfp16-format=ieee $<$<COMPILE_LANGUAGE:C>:-std=gnu17 -Wno-incompatible-pointer-types>)
  set_target_properties(vitagl PROPERTIES CXX_EXTENSIONS ON)

  target_sources(vcg PRIVATE ${V}/libvcgshark.c)
  target_sources(dgms PRIVATE ${SHARED_DIR}/shaders.cpp)
  set(SHADERS ${CMAKE_CURRENT_SOURCE_DIR}/vita/shaders.bin) # made by shaders.py; without it the console compiles all
  if(EXISTS ${SHADERS})
    set_source_files_properties(${SHARED_DIR}/shaders.cpp TARGET_DIRECTORY dgms PROPERTIES COMPILE_DEFINITIONS "SHADERS_FILE=\"${SHADERS}\"" OBJECT_DEPENDS ${SHADERS})
  endif()
  target_link_libraries(dgms PRIVATE vitagl)
endif()

target_link_libraries(dgms PRIVATE vcg mathneon taihen_stub pthread
  SceAppMgr_stub SceAppUtil_stub SceAudio_stub SceAudioIn_stub SceCommonDialog_stub SceCtrl_stub SceDisplay_stub SceGxm_stub SceHid_stub SceIme_stub
  SceKernelDmacMgr_stub SceMotion_stub ScePower_stub SceRtc_stub SceSysmodule_stub SceTouch_stub SceIofilemgr_stub)
# Room for what vita-elf-create adds between code and data; without it that crashes when the code ends just before the data
target_link_options(dgms PRIVATE "-Wl,--defsym=__sce_headroom=0x10000" -Wl,--wrap=sceKernelAllocMemBlockForVM -Wl,--wrap=sceKernelFreeMemBlock
  -Wl,--wrap=sceKernelOpenVMDomain -Wl,--wrap=sceKernelCloseVMDomain)
# UNSAFE: LuaJIT asks for memory that a "safe" app does not get
include("${VITASDK}/share/vita.cmake" REQUIRED)
vita_create_self(eboot.bin dgms UNSAFE)
