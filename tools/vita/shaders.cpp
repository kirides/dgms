// Shaders that come compiled with the engine: shaders.bin, made by shaders.py out of what vitaGL keeps in ux0:data/shader_cache. They are found by
// the hash of their source, as there. One that is not among them, as after a change in the game, is compiled on the console and kept there.
#include <stddef.h>
#include <stdint.h>
#include <string.h>

#ifdef SHADERS_FILE
__asm__(".section .rodata\n.balign 8\nbuilt_shaders:\n.incbin \"" SHADERS_FILE "\"\n.balign 8\n.previous\n");
extern "C" const uint8_t built_shaders[];
#endif

extern "C" uint64_t VITAGL_XXH3_64bits(const void *data, size_t size); // vitaGL's own

static int missed; // looked for by vitaGL, not found

// The file: 24 bytes of what it was made with, their number, then for each: hash, where, size; then the shaders at multiples of 8
struct Entry
{
	uint64_t hash;
	uint32_t at, size;
};

static const void *find(uint64_t hash, size_t *size)
{
#ifdef SHADERS_FILE
	uint32_t count = *(const uint32_t *)(built_shaders + 24);
	const Entry *list = (const Entry *)(built_shaders + 32);
	for (uint32_t i = 0; i < count; i++)
		if (list[i].hash == hash)
		{
			*size = list[i].size;
			return built_shaders + list[i].at;
		}
#endif
	return nullptr;
}

// For vitaGL (gl.patch)
extern "C" const void *vita_builtShader(uint64_t hash, size_t *size)
{
	const void *found = find(hash, size);
	if (!found)
		missed++;
	return found;
}

// For LÖVE (love.patch): what is here has been checked, so it need not be read by glslang again
bool vita_knowsShader(const char *source, size_t length)
{
	size_t size;
	return find(VITAGL_XXH3_64bits(source, length), &size) != nullptr;
}

void vita_shaderCount(int &built, int &others)
{
#ifdef SHADERS_FILE
	built = *(const uint32_t *)(built_shaders + 24);
#else
	built = 0;
#endif
	others = missed;
}
