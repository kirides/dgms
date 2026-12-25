# The module dgms.pictures (tools/vita/pictures.cpp, the same source as on the Vita) for LÖVE's app; engine.sh puts the sources beside this file.
# Android unpacks only libraries whose names begin with "lib", and for require() a name counts from its hyphen on: "lib-dgms.pictures" is this
# file with the function luaopen_dgms_pictures. Nothing here depends on the processor, so it builds for all that LÖVE builds for.
add_library(dgms_pictures SHARED pictures.cpp convert.cpp "${MEGA_LOVE}/src/libraries/lz4/lz4.c")
set_target_properties(dgms_pictures PROPERTIES PREFIX "" OUTPUT_NAME "lib-dgms.pictures" CXX_STANDARD 11 CXX_STANDARD_REQUIRED ON)
target_include_directories(dgms_pictures PRIVATE "${MEGA_LOVE}/src")
# contract: a product and a sum rounded as one, as 64-bit ARM can, would give other colours than the Lua code
target_compile_options(dgms_pictures PRIVATE -O2 -ffp-contract=off "-ffile-prefix-map=${CMAKE_CURRENT_SOURCE_DIR}=pictures" "-ffile-prefix-map=${MEGA_LOVE}=love")
target_link_libraries(dgms_pictures PRIVATE luajit)
