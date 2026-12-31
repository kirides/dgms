# What the PS Vita needs beside the engine: vitaGL (with tools/vita/gl.patch, as LOVE's version has it, and then vita/gl.patch), the shader compiler
# of VitaGX in place of Sony's, and the file that the console starts.
set(VITAGL_DIR "" CACHE PATH "checkout of vitaGL with both patches")
set(VCG_DIR "" CACHE PATH "tools/ of VitaGX")

file(GLOB GL ${VITAGL_DIR}/source/*.c ${VITAGL_DIR}/source/*.cpp ${VITAGL_DIR}/source/utils/*.c ${VITAGL_DIR}/source/utils/*.cpp
  ${VITAGL_DIR}/source/utils/preprocessor/*.c ${VITAGL_DIR}/source/utils/preprocessor/*.cpp)
if(NOT GL)
  message(FATAL_ERROR "VITAGL_DIR and VCG_DIR have to be there, see docs/native.md")
endif()
add_library(vitagl STATIC ${GL})
target_include_directories(vitagl PUBLIC ${VITAGL_DIR}/source)
target_compile_definitions(vitagl PRIVATE SKIP_ERROR_HANDLING HAVE_SHARK_LOG HAVE_SHADER_CACHE SKIP_SPLASHSCREEN VGL_GIT_HASH="a226645")
target_compile_options(vitagl PRIVATE -w -O3 -ffast-math -mtune=cortex-a9 -mfpu=neon -mfp16-format=ieee $<$<COMPILE_LANGUAGE:C>:-std=gnu17 -Wno-incompatible-pointer-types>)
set_target_properties(vitagl PROPERTIES CXX_EXTENSIONS ON)

set(V ${VCG_DIR}/vcg)
set(G ${VCG_DIR}/gxptool)
add_library(vcg STATIC ${V}/libvcgshark.c ${V}/libvcg.c ${V}/pp.c ${V}/parse.c ${V}/gen.c ${G}/mem.c ${G}/gxp.c ${G}/usse.c ${G}/gxptext.c ${G}/shortform.c)
target_compile_options(vcg PRIVATE -O2 -std=gnu11 -w)

target_sources(dgms PRIVATE vita/vita.cpp ${SHARED_DIR}/keyboard.cpp ${SHARED_DIR}/shaders.cpp)
set(SHADERS ${CMAKE_CURRENT_SOURCE_DIR}/vita/shaders.bin) # made by shaders.py; without it the console compiles all
if(EXISTS ${SHADERS})
  set_source_files_properties(${SHARED_DIR}/shaders.cpp TARGET_DIRECTORY dgms PROPERTIES COMPILE_DEFINITIONS "SHADERS_FILE=\"${SHADERS}\"" OBJECT_DEPENDS ${SHADERS})
endif()
target_link_libraries(dgms PRIVATE vitagl vcg mathneon taihen_stub pthread
  SceAppMgr_stub SceAppUtil_stub SceAudio_stub SceAudioIn_stub SceCommonDialog_stub SceCtrl_stub SceDisplay_stub SceGxm_stub SceHid_stub SceIme_stub
  SceKernelDmacMgr_stub SceMotion_stub ScePower_stub SceRtc_stub SceSysmodule_stub SceTouch_stub SceIofilemgr_stub)
# Room for what vita-elf-create adds between code and data; without it that crashes when the code ends just before the data
target_link_options(dgms PRIVATE "-Wl,--defsym=__sce_headroom=0x10000" -Wl,--wrap=sceKernelAllocMemBlockForVM -Wl,--wrap=sceKernelFreeMemBlock
  -Wl,--wrap=sceKernelOpenVMDomain -Wl,--wrap=sceKernelCloseVMDomain)
# UNSAFE: LuaJIT asks for memory that a "safe" app does not get
include("${VITASDK}/share/vita.cmake" REQUIRED)
vita_create_self(eboot.bin dgms UNSAFE)
