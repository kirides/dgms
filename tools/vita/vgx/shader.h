// The shaders of LÖVE, compiled by VitaGX's compiler vcg. Pixel shaders with a plain `effect` only; the vertex shader is always LÖVE's own.
#pragma once
#include "device.h"
#include "graphics/Shader.h"
#include "graphics/ShaderStage.h"
#include "graphics/vertex.h"
#include <map>

namespace love
{
namespace graphics
{
namespace vgx
{

class ShaderStage final : public love::graphics::ShaderStage
{
public:
	ShaderStage(love::graphics::Graphics *gfx, StageType stage, const std::string &source, bool gles, const std::string &cachekey);
	virtual ~ShaderStage() {}
	ptrdiff_t getHandle() const override { return (ptrdiff_t) program; }
	bool loadVolatile() override { return true; }
	void unloadVolatile() override {}

	std::string uniforms; // of a pixel shader: "float3 fill", one in each line
	const void *getClipped();   // the same, but it leaves out what is not in the scissor

private:
	std::string code;
	const void *program = nullptr, *clipped = nullptr; // pixel shaders only
};

class Shader final : public love::graphics::Shader
{
public:
	Shader(love::graphics::ShaderStage *vertex, love::graphics::ShaderStage *pixel);
	virtual ~Shader();

	void attach() override;
	std::string getWarnings() const override { return ""; }
	int getVertexAttributeIndex(const std::string &name) override;
	const UniformInfo *getUniformInfo(const std::string &name) const override;
	const UniformInfo *getUniformInfo(BuiltinUniform builtin) const override;
	void updateUniform(const UniformInfo *info, int count) override;
	void sendTextures(const UniformInfo *info, Texture **textures, int count) override;
	bool hasUniform(const std::string &name) const override { return uniforms.find(name) != uniforms.end(); }
	ptrdiff_t getHandle() const override { return (ptrdiff_t) this; }
	void setVideoTextures(Texture *, Texture *, Texture *) override {}

	// Where the vertices of a draw come from
	struct Input
	{
		const vertex::Attributes *attributes;
		const vertex::BufferBindings *buffers;
		size_t skip; // vertices
		bool index32;
		Input(const vertex::Attributes *a, const vertex::BufferBindings *b) : attributes(a), buffers(b), skip(0), index32(false) {}
	};

	// Makes the next draw use this shader. clip: cut at `scissor` (left, top, right, bottom in px). texture: null for white
	void prepare(const Input &in, const float *transform, const float *color, const float *scissor, bool clip, Texture *texture, float w, float h);

	static int switches;

private:
	struct Program
	{
		vgxProgram vgx;
		vgxUniform transform, color, scissor, screen;
		bool hasScreen;
		std::vector<std::pair<const std::vector<float> *, vgxUniform>> uniforms;
		uint32_t seen = 0; // the change of the uniforms it has
	};
	Program *getProgram(const Input &in, bool clip, int streams[3]);

	std::map<std::string, UniformInfo> uniforms; // LÖVE writes new values into them before updateUniform
	std::map<std::string, std::vector<float>> values; // what draws take
	std::vector<std::pair<const UniformInfo *, int>> samplers; // and their units
	std::map<std::vector<uint32_t>, Program *> programs;
	uint32_t changes = 1;
	int mainUnit = -1;
};

} // vgx
} // graphics
} // love
