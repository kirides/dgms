// shaders.bin is made by shaders.py out of the files that this keeps in FOLDER. A shader is found by the hash of its Cg, its define and VitaGX's
// commit, so one that no longer fits is not found, and compiled on the console.
#include "compiled.h"
#include "translate.h"
#include "common/Exception.h"
#include <psp2/io/fcntl.h>
#include <psp2/io/stat.h>
#include <map>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#ifdef SHADERS_FILE
__asm__(".section .rodata\n.balign 16\nbuilt_shaders:\n.incbin \"" SHADERS_FILE "\"\n.balign 16\n.previous\n");
extern "C" const uint8_t built_shaders[];
#endif

namespace love
{
namespace graphics
{
namespace vgx
{

#ifndef FOLDER // native/ has its own
#define FOLDER "ux0:data/shader_cache/DGWD00001-vgx"
#endif

// The file: VitaGX's commit (40 bytes), the number of shaders, 4 bytes, then for each: hash, where, size; then the shaders at multiples of 8.
// A shader: how long its first part is (4 bytes), its uniforms, zeros up to a multiple of 8, the program. Size 0: a checked vertex shader
struct Entry
{
	uint64_t hash;
	uint32_t at, size;
};

static int missed;

static uint64_t getHash(const std::string &source, const char *define)
{
	uint64_t h = 14695981039346656037ull; // FNV-1a
	for (const char *s : {VITAGX_COMMIT, define ? define : ""})
	{
		for (; *s; s++)
			h = (h ^ (uint8_t) *s) * 1099511628211ull;
		h *= 1099511628211ull;
	}
	for (char c : source)
		h = (h ^ (uint8_t) c) * 1099511628211ull;
	return h;
}

static const Entry *find(uint64_t hash)
{
#ifdef SHADERS_FILE
	const Entry *list = (const Entry *) (built_shaders + 48);
	for (uint32_t i = 0; i < *(const uint32_t *) (built_shaders + 40); i++)
		if (list[i].hash == hash)
			return list + i;
#endif
	return nullptr;
}

static Compiled open(const uint8_t *m)
{
	return {(const char *) m + 4, m + *(const uint32_t *) m};
}

static bool isWhole(const uint8_t *m, size_t size)
{
	if (size < 16)
		return false;
	uint32_t first = *(const uint32_t *) m;
	return first >= 8 && first % 8 == 0 && first + 16 <= size && !m[first - 1] && !memcmp(m + first, "GXP", 4)
		&& *(const uint32_t *) (m + first + 8) <= size - first;
}

static std::string getPath(uint64_t hash)
{
	char path[96];
	snprintf(path, sizeof(path), FOLDER "/%016llx", (unsigned long long) hash);
	return path;
}

static uint8_t *load(uint64_t hash)
{
	SceUID f = sceIoOpen(getPath(hash).c_str(), SCE_O_RDONLY, 0);
	if (f < 0)
		return nullptr;
	SceOff size = sceIoLseek(f, 0, SCE_SEEK_END);
	sceIoLseek(f, 0, SCE_SEEK_SET);
	uint8_t *m = size >= 16 && size < 1024 * 1024 ? (uint8_t *) malloc((size_t) size) : nullptr;
	bool good = m && sceIoRead(f, m, (SceSize) size) == (int) size && isWhole(m, (size_t) size);
	sceIoClose(f);
	if (good)
		return m;
	free(m);
	return nullptr;
}

// It works without the file as well, so errors are left alone
static void keep(uint64_t hash, const void *m, size_t size)
{
	sceIoMkdir("ux0:data/shader_cache", 0777);
	sceIoMkdir(FOLDER, 0777);
	SceUID f = sceIoOpen(getPath(hash).c_str(), SCE_O_WRONLY | SCE_O_CREAT | SCE_O_TRUNC, 0777);
	if (f < 0)
		return;
	if (size > 0)
		sceIoWrite(f, m, size);
	sceIoClose(f);
}

static uint8_t *compile(const char *name, const std::string &source, vcgStage stage, const char *define, size_t &size)
{
	static char params[2048];
	char log[512];
	void *gxp = nullptr;
	size_t length = 0;
	vcgOptions o;
	memset(&o, 0, sizeof(o));
	o.name = name;
	o.entry = "main";
	o.stage = stage;
	o.defines = &define;
	o.defineCount = define ? 1 : 0;
	o.params = params;
	o.paramsSize = sizeof(params);
	params[0] = 0;
	if (vcgCompile(source.c_str(), &o, &gxp, &length, log, sizeof(log)) < 0)
		throw love::Exception("Cannot compile %s shader code:\n%s", name, log);
	uint32_t first = (4 + strlen(params) + 1 + 7) / 8 * 8;
	size = first + length;
	uint8_t *m = (uint8_t *) calloc(1, size);
	if (m)
	{
		*(uint32_t *) m = first;
		strcpy((char *) m + 4, params);
		memcpy(m + first, gxp, length);
	}
	vcgFree(gxp);
	if (!m)
		throw love::Exception("Out of memory.");
	return m;
}

const Compiled &getCompiled(const char *name, const std::string &source, vcgStage stage, const char *define)
{
	static std::map<uint64_t, Compiled> all;
	uint64_t hash = getHash(source, define);
	auto it = all.find(hash);
	if (it != all.end())
		return it->second;
#ifdef SHADERS_FILE
	const Entry *built = find(hash);
	if (built && built->size)
		return all[hash] = open(built_shaders + built->at);
#endif
	missed++;
	uint8_t *m = load(hash);
	if (!m)
	{
		size_t size;
		m = compile(name, source, stage, define, size);
		keep(hash, m, size);
	}
	return all[hash] = open(m);
}

void checked(const std::string &source)
{
	uint64_t hash = getHash(source, nullptr);
	if (!find(hash))
		keep(hash, nullptr, 0);
}

} // vgx
} // graphics
} // love

// For LÖVE (love.patch): what comes with the engine has been checked, so it need not be read by glslang again
bool vita_knowsShader(const char *source, size_t length)
{
	using namespace love::graphics::vgx;
	std::string s(source, length);
	return find(getHash(s, nullptr)) || find(getHash(Source(s).getPixel(), nullptr));
}

void vita_shaderCount(int &built, int &others)
{
	using namespace love::graphics::vgx;
	built = 0;
#ifdef SHADERS_FILE
	const Entry *list = (const Entry *) (built_shaders + 48);
	for (uint32_t i = 0; i < *(const uint32_t *) (built_shaders + 40); i++)
		built += list[i].size > 0;
#endif
	others = missed;
}
