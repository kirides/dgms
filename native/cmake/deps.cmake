# The libraries, each at one version. DGMS_DEPS names a folder that has them already (luajit, sdl, freetype, zlib, lz4, stb), then nothing is
# fetched.
include(FetchContent)
set(DGMS_DEPS "" CACHE PATH "Folder with the sources of the libraries, instead of fetching them")

function(dgms_source name repository tag)
  string(TOUPPER ${name} up)
  if(DGMS_DEPS)
    set(FETCHCONTENT_SOURCE_DIR_${up} ${DGMS_DEPS}/${name} CACHE PATH "" FORCE)
  endif()
  FetchContent_Declare(${name} GIT_REPOSITORY ${repository} GIT_TAG ${tag} GIT_SHALLOW FALSE SOURCE_SUBDIR none ${ARGN})
  FetchContent_MakeAvailable(${name})
  set(${name}_SOURCE_DIR ${${name}_SOURCE_DIR} PARENT_SCOPE)
endfunction()

dgms_source(luajit https://github.com/LuaJIT/LuaJIT.git 773f94a0dc)
dgms_source(lz4 https://github.com/lz4/lz4.git v1.8.0)
dgms_source(stb https://github.com/nothings/stb.git af1a5bc352164740c1cc1354942b1c6b72eacb8a)
dgms_source(sdl https://github.com/libsdl-org/SDL.git release-3.4.12)
dgms_source(freetype https://github.com/freetype/freetype.git VER-2-15-0)
dgms_source(zlib https://github.com/madler/zlib.git v1.4)

set(SDL_SHARED OFF CACHE BOOL "" FORCE)
set(SDL_STATIC ON CACHE BOOL "" FORCE)
set(SDL_TEST_LIBRARY OFF CACHE BOOL "" FORCE)
set(SDL_TESTS OFF CACHE BOOL "" FORCE)
set(SDL_EXAMPLES OFF CACHE BOOL "" FORCE)
set(SDL_INSTALL OFF CACHE BOOL "" FORCE)
set(SDL_GPU OFF CACHE BOOL "" FORCE)    # drawing goes through rhi/
set(SDL_RENDER OFF CACHE BOOL "" FORCE)
set(SDL_CAMERA OFF CACHE BOOL "" FORCE)
add_subdirectory(${sdl_SOURCE_DIR} ${CMAKE_BINARY_DIR}/sdl EXCLUDE_FROM_ALL)

foreach(off ZLIB BZIP2 PNG HARFBUZZ BROTLI)
  set(FT_DISABLE_${off} ON CACHE BOOL "" FORCE)
endforeach()
add_subdirectory(${freetype_SOURCE_DIR} ${CMAKE_BINARY_DIR}/freetype EXCLUDE_FROM_ALL)

file(GLOB ZLIB_C ${zlib_SOURCE_DIR}/*.c)
list(FILTER ZLIB_C EXCLUDE REGEX "/gz[a-z]+\\.c$")
add_library(zlib_static STATIC EXCLUDE_FROM_ALL ${ZLIB_C})
target_include_directories(zlib_static PUBLIC ${zlib_SOURCE_DIR})
target_compile_options(zlib_static PRIVATE -w)

set(LZ4_DIR ${lz4_SOURCE_DIR}/lib)
set(STB_DIR ${stb_SOURCE_DIR})
# tools/vita/ asks for libraries/lz4/lz4.h, as LÖVE has it
file(MAKE_DIRECTORY ${CMAKE_BINARY_DIR}/include/libraries/lz4)
configure_file(${LZ4_DIR}/lz4.h ${CMAKE_BINARY_DIR}/include/libraries/lz4/lz4.h COPYONLY)
