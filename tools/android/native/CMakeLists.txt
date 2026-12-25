# The game's C++ (tools/vita/, the same source as on the Vita) for LÖVE's app: dgms.pictures and dgms.synth, each a library of its own, which
# src/cpp.lua finds. engine.sh puts the sources beside this file. Android unpacks only libraries whose names begin with "lib", and for require()
# a name counts from its hyphen on: "lib-dgms.synth" is that file with the function luaopen_dgms_synth.
# Nothing here depends on the processor, so it builds for all that LÖVE builds for.
function(part NAME)
	add_library(dgms_${NAME} SHARED ${ARGN})
	set_target_properties(dgms_${NAME} PROPERTIES PREFIX "" OUTPUT_NAME "lib-dgms.${NAME}" CXX_STANDARD 11 CXX_STANDARD_REQUIRED ON)
	target_include_directories(dgms_${NAME} PRIVATE "${MEGA_LOVE}/src")
	# contract: a product and a sum rounded as one, as 64-bit ARM can, would give other results than the Lua code
	target_compile_options(dgms_${NAME} PRIVATE -O2 -ffp-contract=off "-ffile-prefix-map=${CMAKE_CURRENT_SOURCE_DIR}=native"
		"-ffile-prefix-map=${MEGA_LOVE}=love")
	target_link_libraries(dgms_${NAME} PRIVATE luajit)
endfunction()
part(pictures pictures.cpp convert.cpp "${MEGA_LOVE}/src/libraries/lz4/lz4.c")
part(synth mixer.cpp synth.cpp)
