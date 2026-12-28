// Compiled shaders: those that come with the engine (shaders.bin), those this console has compiled before, and the compiler for all others
#pragma once
#include <string>
extern "C"
{
#include "libvcg.h"
}

namespace love
{
namespace graphics
{
namespace vgx
{

struct Compiled
{
	const char *uniforms; // "float3 fill", one in each line
	const void *program;
};

// Never given back: there are few, and the same source gives the same one again. define: null for none
const Compiled &getCompiled(const char *name, const std::string &source, vcgStage stage, const char *define = nullptr);
// Remembers that glslang found no fault in the source of a vertex shader, for shaders.py
void checked(const std::string &vertexSource);
// Makes Cg of a pixel shader of LÖVE (shader.cpp)
std::string translate(const std::string &source);

} // vgx
} // graphics
} // love
