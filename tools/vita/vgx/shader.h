// The shaders of LÖVE, compiled by VitaGX's compiler vcg: those with a plain `effect`, and `position` if they have vertex shaders.
#pragma once
#include "device.h"
#include "translate.h"
#include "graphics/Shader.h"
#include "graphics/ShaderStage.h"
#include "graphics/vertex.h"
#include <map>
#include <memory>

namespace love
{
namespace graphics
{
namespace vgx
{

class ShaderStage final : public love::graphics::ShaderStage
{
public:
	// standard: LÖVE's own
	ShaderStage(love::graphics::Graphics *gfx, StageType stage, const std::string &source, bool gles, const std::string &cachekey, bool standard);
	virtual ~ShaderStage() {}
	ptrdiff_t getHandle() const override { return (ptrdiff_t) this; }
	bool loadVolatile() override { return true; }
	void unloadVolatile() override {}

	std::string uniforms; // "float3 fill", one in each line
	const void *getPixel(bool clip); // clip: it leaves out what is not in the scissor
	const void *getVertex(int position, int texcoord); // how many numbers the vertices have for these
	// Without the standard vertex shader, which has none of these
	std::vector<Source::Variable> varyings, attributes;

private:
	std::unique_ptr<Source> source; // null for the standard vertex shader
	std::string code;                // of a pixel shader
	const void *programs[2] = {};    // of a pixel shader
	std::map<int, const void *> vertices;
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

	struct Matrices { const float *all, *transform, *projection; };

	// Makes the next draw use this shader. clip: cut at `scissor` (left, top, right, bottom in px). texture: null for white
	void prepare(const Input &in, const Matrices &matrices, const float *color, const float *scissor, bool clip, Texture *texture, float w, float h);

	static int switches;

private:
	struct Value { std::vector<float> numbers; uint32_t change = 1; };
	struct Place { const Value *value; vgxUniform at; uint32_t seen; }; // seen: the change of the value it has
	struct Fixed { vgxUniform at; bool there; };                        // what LÖVE gives to all shaders
	struct Program
	{
		vgxProgram vgx;
		Fixed all, transform, projection, color, scissor, screen;
		std::vector<Place> uniforms;
		uint32_t seen = 0; // the last change of all
	};
	// Attributes that lie in the same vertices share a stream, as there are only four
	struct Stream { const uint8 *memory; int stride; };
	struct Streams { Stream list[VGX_MAX_STREAMS]; int count = 0; };
	static const uint8 *constants; // for what the vertices do not have: no place in a texture, and white
	Program *getProgram(const Input &in, bool clip, Streams &streams);
	void addUniforms(const std::string &list);

	std::map<std::string, UniformInfo> uniforms; // LÖVE writes new values into them before updateUniform
	std::map<std::string, Value> values; // what draws take
	std::vector<std::pair<const UniformInfo *, int>> samplers; // and their units
	std::map<std::vector<uint32_t>, Program *> programs;
	std::vector<uint32_t> key; // of the last draw
	Program *last = nullptr;
	uint32_t changes = 1;
	int mainUnit = -1;
};

} // vgx
} // graphics
} // love
