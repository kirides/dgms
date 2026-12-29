# LÖVE 11.5 (L0Wigh/love-vita) for PS Vita with vitaGL.
# cmake -G Ninja -S port -B build -DCMAKE_TOOLCHAIN_FILE=$VITASDK/share/vita.toolchain.cmake -DLOVE_DIR=... -DCMAKE_BUILD_TYPE=Release
cmake_minimum_required(VERSION 3.16)
project(love_vita C CXX)
set(LOVE_DIR "" CACHE PATH "checkout of love-vita")
set(VITAGL_DIR "" CACHE PATH "checkout of vitaGL")
set(VGX_DIR "" CACHE PATH "checkout of VitaGX: LÖVE draws with it and not with vitaGL, see vgx/")
set(VCG_DIR "" CACHE PATH "tools of VitaGX: its shader compiler takes the place of Sony's")
set(ENGINE_ID "" CACHE STRING "which engine this is, see engine.sh")
set(S ${LOVE_DIR}/src)
set(CMAKE_CXX_STANDARD 11)
# The same source gives the same bytes, in whatever folder it is (docs/reproducible.md)
add_compile_options(-ffile-prefix-map=${LOVE_DIR}=love $<$<BOOL:${VITAGL_DIR}>:-ffile-prefix-map=${VITAGL_DIR}=vitaGL> -ffile-prefix-map=${CMAKE_CURRENT_SOURCE_DIR}=vita
  -ffile-prefix-map=${VITASDK}=vitasdk)
set(CMAKE_CXX_EXTENSIONS ON)

file(GLOB_RECURSE SRC ${S}/common/*.c* ${S}/modules/*.c*)
file(GLOB_RECURSE LIBS ${S}/libraries/*.c ${S}/libraries/*.cpp ${S}/libraries/*.cc)
list(FILTER SRC INCLUDE REGEX "\\.(c|cpp)$")
list(FILTER LIBS EXCLUDE REGEX "/(enet|luasocket|OSDependent/Windows)/")
set_source_files_properties(${CMAKE_CURRENT_SOURCE_DIR}/vita.cpp PROPERTIES COMPILE_DEFINITIONS "ENGINE_ID=\"${ENGINE_ID}\"")
file(GLOB PORT ${CMAKE_CURRENT_SOURCE_DIR}/*.c ${CMAKE_CURRENT_SOURCE_DIR}/*.cpp)
list(APPEND PORT ${CMAKE_CURRENT_SOURCE_DIR}/../syncthing/client.cpp ${CMAKE_CURRENT_SOURCE_DIR}/../syncthing/wire.cpp) # for sync.cpp

if(NOT VGX_DIR)
# vitaGL as VitaSDK's package builds it, but it keeps the shaders it has compiled (ux0:data/shader_cache/<title id>): the console takes about
# half a second for each, in the middle of the game.
file(GLOB GL ${VITAGL_DIR}/source/*.c ${VITAGL_DIR}/source/*.cpp ${VITAGL_DIR}/source/utils/*.c ${VITAGL_DIR}/source/utils/*.cpp
  ${VITAGL_DIR}/source/utils/preprocessor/*.c ${VITAGL_DIR}/source/utils/preprocessor/*.cpp)
add_library(vitagl_cached STATIC ${GL})
target_include_directories(vitagl_cached PRIVATE ${VITAGL_DIR}/source)
target_compile_definitions(vitagl_cached PRIVATE SKIP_ERROR_HANDLING HAVE_SHADER_CACHE SKIP_SPLASHSCREEN VGL_GIT_HASH="a226645")
target_compile_options(vitagl_cached PRIVATE -w -O3 -ffast-math -mtune=cortex-a9 -mfpu=neon -mfp16-format=ieee
  $<$<COMPILE_LANGUAGE:C>:-Wno-incompatible-pointer-types>)

# What compiles the shaders of vitaGL: Sony's compiler, which has to be on the console, or vcg with the same functions
set(SHADERS vitashark SceShaccCgExt SceShaccCg_stub)
if(VCG_DIR)
  set(V ${VCG_DIR}/vcg)
  set(G ${VCG_DIR}/gxptool)
  add_library(vcg STATIC ${V}/libvcgshark.c ${V}/libvcg.c ${V}/pp.c ${V}/parse.c ${V}/gen.c ${G}/mem.c ${G}/gxp.c ${G}/usse.c ${G}/gxptext.c
    ${G}/shortform.c)
  target_compile_options(vcg PRIVATE -O2 -std=gnu11 -w -ffile-prefix-map=${VCG_DIR}=vcg)
  set_property(SOURCE ${CMAKE_CURRENT_SOURCE_DIR}/vita.cpp APPEND PROPERTY COMPILE_DEFINITIONS OWN_SHADERS)
  set(SHADERS vcg)
  # The shaders that come compiled with the engine
  if(EXISTS ${CMAKE_CURRENT_SOURCE_DIR}/shaders.bin)
    set_source_files_properties(${CMAKE_CURRENT_SOURCE_DIR}/shaders.cpp PROPERTIES
      COMPILE_DEFINITIONS "SHADERS_FILE=\"${CMAKE_CURRENT_SOURCE_DIR}/shaders.bin\"" OBJECT_DEPENDS ${CMAKE_CURRENT_SOURCE_DIR}/shaders.bin)
  endif()
endif()
set(DRAWS vitagl_cached ${SHADERS} mathneon)
else()
# Only the parts of VitaGX that vgx/ needs, and its shader compiler. SDL calls some functions of vitaGL: vgx/device.cpp has them.
set(V ${VGX_DIR}/tools/vcg)
set(G ${VGX_DIR}/tools/gxptool)
include(${VGX_DIR}/cmake/EmbedBinary.cmake)
foreach(CLEAR vgx_clear_v vgx_clear_f)
  embed_binary(${VGX_DIR}/shaders/${CLEAR}.gxp ${CLEAR}_gxp ${CMAKE_CURRENT_BINARY_DIR}/${CLEAR}_gxp.c)
endforeach()
add_library(vgx STATIC ${VGX_DIR}/src/vgx_core.c ${VGX_DIR}/src/vgx_mem.c ${VGX_DIR}/src/vgx_program.c ${VGX_DIR}/src/vgx_texture.c
  ${VGX_DIR}/src/vgx_draw.c ${VGX_DIR}/src/vgx_profile.c ${CMAKE_CURRENT_BINARY_DIR}/vgx_clear_v_gxp.c ${CMAKE_CURRENT_BINARY_DIR}/vgx_clear_f_gxp.c
  ${V}/libvcg.c ${V}/pp.c ${V}/parse.c ${V}/gen.c ${G}/mem.c ${G}/gxp.c ${G}/usse.c ${G}/gxptext.c ${G}/shortform.c)
target_include_directories(vgx PUBLIC ${VGX_DIR}/include ${V})
target_compile_options(vgx PRIVATE -w -O2 -std=gnu11 -mcpu=cortex-a9 -mfpu=neon -ffile-prefix-map=${VGX_DIR}=VitaGX
  -ffile-prefix-map=${CMAKE_CURRENT_BINARY_DIR}=build)
list(FILTER SRC EXCLUDE REGEX "/graphics/opengl/")
list(FILTER LIBS EXCLUDE REGEX "/libraries/glad/")
file(GLOB VGX ${CMAKE_CURRENT_SOURCE_DIR}/vgx/*.cpp)
list(APPEND PORT ${VGX})
set(SHADERS "VITAGX_COMMIT=\"${VITAGX_COMMIT}\"")
if(EXISTS ${CMAKE_CURRENT_SOURCE_DIR}/vgx/shaders.bin)
  list(APPEND SHADERS "SHADERS_FILE=\"${CMAKE_CURRENT_SOURCE_DIR}/vgx/shaders.bin\"")
  set_property(SOURCE ${CMAKE_CURRENT_SOURCE_DIR}/vgx/compiled.cpp PROPERTY OBJECT_DEPENDS ${CMAKE_CURRENT_SOURCE_DIR}/vgx/shaders.bin)
endif()
set_property(SOURCE ${CMAKE_CURRENT_SOURCE_DIR}/vgx/compiled.cpp PROPERTY COMPILE_DEFINITIONS ${SHADERS})
list(FILTER PORT EXCLUDE REGEX "/shaders\\.cpp$") # those of vitaGL
set(DRAWS vgx)
add_compile_definitions(VITA_VGX)
add_link_options(-Wl,--wrap=sceGxmPadHeartbeat -Wl,--wrap=_exit)
endif()

add_executable(love ${S}/love.cpp ${SRC} ${LIBS} ${PORT})
set(INC ${VITASDK}/arm-vita-eabi/include)
target_include_directories(love PRIVATE ${CMAKE_CURRENT_SOURCE_DIR} ${S} ${S}/modules ${S}/libraries ${S}/libraries/physfs ${S}/libraries/enet/libenet/include
  ${INC}/SDL2 ${INC}/freetype2 ${INC}/luajit-2.1 ${INC}/AL ${INC}/libmodplug)
target_compile_definitions(love PRIVATE HAS_SOCKLEN_T LOVE_BUILD_EXE)
target_compile_options(love PRIVATE -w -mcpu=cortex-a9 -mfpu=neon -fno-strict-aliasing)
# glslang only checks each shader once, but with -O3 it keeps this compiler busy for minutes, one file alone for more than two. The game
# has no EXR pictures.
file(GLOB_RECURSE SLOW ${S}/libraries/glslang/*.cpp)
set_source_files_properties(${SLOW} ${S}/modules/image/magpie/EXRHandler.cpp PROPERTIES COMPILE_OPTIONS -O1)
target_link_libraries(love
  SDL2 ${DRAWS}
  luajit-5.1 dl taihen_stub openal freetype png16 bz2 modplug mpg123 vorbisfile vorbis theoradec ogg z m pthread stdc++
  SceAppMgr_stub SceAppUtil_stub SceAudio_stub SceAudioIn_stub SceCommonDialog_stub SceCtrl_stub SceDisplay_stub SceGxm_stub SceHid_stub
  SceIme_stub SceKernelDmacMgr_stub SceMotion_stub ScePower_stub SceRtc_stub SceSysmodule_stub SceTouch_stub SceIofilemgr_stub SceSblSsMgr_stub
  curl ssl crypto zstd z SceNet_stub SceNetCtl_stub pthread)

# Room for what vita-elf-create adds between code and data; without it that crashes when the code ends just before the data.
target_link_options(love PRIVATE "-Wl,--defsym=__sce_headroom=0x10000" -Wl,--wrap=sceKernelAllocMemBlockForVM -Wl,--wrap=sceKernelFreeMemBlock
  -Wl,--wrap=sceKernelOpenVMDomain -Wl,--wrap=sceKernelCloseVMDomain -Wl,--wrap=inet_pton -Wl,--wrap=setjmp -Wl,--wrap=longjmp
  # for times.cpp
  -Wl,--wrap=vglSwapBuffers -Wl,--wrap=sceGxmFinish -Wl,--wrap=sceGxmTransferFinish -Wl,--wrap=sceGxmNotificationWait
  -Wl,--wrap=sceGxmDisplayQueueAddEntry -Wl,--wrap=sceGxmBeginScene -Wl,--wrap=sceGxmEndScene -Wl,--wrap=sceKernelWaitSema
  -Wl,--wrap=sceKernelDelayThread -Wl,--wrap=sceKernelDelayThreadCB)
# UNSAFE: LuaJIT asks for memory that a "safe" app does not get.
include("${VITASDK}/share/vita.cmake" REQUIRED)
vita_create_self(eboot.bin love UNSAFE)
