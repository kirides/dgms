# The native engine: a program in C++ that owns the state of the game and draws it, and runs the Lua of the game and of mods on top.
# See docs/native.md. Clang only:
#
#   cmake --preset release && cmake --build --preset release
cmake_minimum_required(VERSION 3.25)
project(dgms_native LANGUAGES C CXX)
if(NOT CMAKE_CXX_COMPILER_ID MATCHES "Clang" AND NOT VITA) # VitaSDK only has GCC
  message(FATAL_ERROR "The native engine is built with Clang: -DCMAKE_C_COMPILER=clang -DCMAKE_CXX_COMPILER=clang++")
endif()
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS ${VITA}) # there only they bring the functions of POSIX
set(CMAKE_C_STANDARD 11)
if(NOT VITA) # its programs know no such addresses
  set(CMAKE_POSITION_INDEPENDENT_CODE ON)
endif()
set(CMAKE_EXPORT_COMPILE_COMMANDS ON)
if(WIN32)
  set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>")
endif()

# What draws: each is one folder in rhi/ and one line in rhi/device.cpp. Later: DGMS_D3D11 (Windows)
set(GXM OFF)
if(VITA)
  set(GXM ON)
endif()
option(DGMS_GXM "The backend for the PS Vita, with VitaGX" ${GXM})
option(DGMS_GL "The backend for OpenGL and OpenGL ES; on the PS Vita through vitaGL, with DGMS_GXM=OFF" ON)
if(DGMS_GXM)
  set(DGMS_GL OFF)
endif()

include(cmake/deps.cmake)
include(cmake/luajit.cmake)

# The state of the game and its rules. No window, no graphics, no LÖVE: what a server or a test needs
file(GLOB CORE CONFIGURE_DEPENDS core/*.cpp rules/*.cpp lua/*.cpp)
add_library(dgms_core OBJECT ${CORE})
target_include_directories(dgms_core PUBLIC .)
target_link_libraries(dgms_core PUBLIC luajit_static)
target_compile_options(dgms_core PRIVATE -Wall -Wextra -ffp-contract=off)

# Drawing: the thin layer over the graphics API, and what is drawn with it
file(GLOB RHI CONFIGURE_DEPENDS rhi/*.cpp rhi/none/*.cpp)
if(DGMS_GL)
  file(GLOB RHI_GL CONFIGURE_DEPENDS rhi/gl/*.cpp)
endif()
if(DGMS_GXM)
  file(GLOB RHI_GXM CONFIGURE_DEPENDS rhi/gxm/*.cpp)
endif()
add_library(dgms_rhi STATIC ${RHI} ${RHI_GL} ${RHI_GXM})
target_include_directories(dgms_rhi PUBLIC .)
target_compile_definitions(dgms_rhi PRIVATE $<$<BOOL:${DGMS_GL}>:DGMS_GL> $<$<BOOL:${DGMS_GXM}>:DGMS_GXM>)
target_compile_options(dgms_rhi PRIVATE -Wall -Wextra)
target_link_libraries(dgms_rhi PRIVATE dgms_sdl) # only for the headers of OpenGL and to load its functions

# Pictures and sound: the C++ that LÖVE's versions of the game use as well
set(SHARED_DIR ${CMAKE_CURRENT_SOURCE_DIR}/../tools/vita)
add_library(dgms_media STATIC ${SHARED_DIR}/pictures.cpp ${SHARED_DIR}/convert.cpp ${SHARED_DIR}/mixer.cpp ${SHARED_DIR}/synth.cpp ${LZ4_DIR}/lz4.c ${LZ4_DIR}/lz4hc.c)
target_include_directories(dgms_media PUBLIC ${LZ4_DIR}/.. PRIVATE ${SHARED_DIR} cmake/include)
target_include_directories(dgms_media PRIVATE ${CMAKE_BINARY_DIR}/include)
target_link_libraries(dgms_media PUBLIC luajit_static)
if(VITA)
  target_include_directories(dgms_media BEFORE PRIVATE vita/compat)
  target_link_libraries(dgms_media PRIVATE dgms_sdl)
endif()
# lua/views.h: they are handed views of the state as well as tables
set(VIEWS "$<$<COMPILE_LANGUAGE:CXX>:SHELL:-include ${CMAKE_CURRENT_SOURCE_DIR}/lua/views.h>")
target_compile_options(dgms_media PRIVATE -ffp-contract=off ${VIEWS})

file(GLOB LOVE CONFIGURE_DEPENDS love/*.cpp)
if(ANDROID) # a library that the Java part of SDL loads and calls
  add_library(dgms SHARED main.cpp ${LOVE})
  target_link_libraries(dgms PRIVATE log)
  add_library(dgms_stub SHARED android/stub.c) # see android/apk.py
else()
  add_executable(dgms main.cpp ${LOVE})
endif()
target_compile_options(dgms PRIVATE -Wall -Wextra ${VIEWS})
target_include_directories(dgms PRIVATE ${STB_DIR} ${LZ4_DIR})
target_link_libraries(dgms PRIVATE dgms_core dgms_rhi dgms_media dgms_sdl freetype zlib_static)
if(WIN32)
  target_compile_definitions(dgms PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN _CRT_SECURE_NO_WARNINGS _USE_MATH_DEFINES)
  target_link_libraries(dgms PRIVATE bcrypt)
endif()

if(VITA)
  include(vita/app.cmake)
  return() # the tests run on this computer
endif()

enable_testing()
find_package(Python3 COMPONENTS Interpreter)
if(Python3_Interpreter_FOUND)
  add_test(NAME lua COMMAND ${Python3_EXECUTABLE} ${CMAKE_CURRENT_SOURCE_DIR}/tests/run.py $<TARGET_FILE:dgms>
    WORKING_DIRECTORY ${CMAKE_CURRENT_SOURCE_DIR}/..)
endif()
