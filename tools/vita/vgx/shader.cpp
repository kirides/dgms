#include "shader.h"
#include "compiled.h"
#include "resources.h"
#include "graphics/Graphics.h"
#include <algorithm>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

namespace love
{
namespace graphics
{
namespace vgx
{

// What LÖVE draws with if a shader has no `position`
static const char STANDARD[] = R"(
uniform float4x4 loveAll;
uniform float4 loveColor;
void main(float2 loveIn_VertexPosition, float2 loveIn_VertexTexCoord, float4 loveIn_VertexColor,
	out float4 position : POSITION, out float2 uv : TEXCOORD0, out float4 color : TEXCOORD1, out float size : PSIZE)
{
	size = 1.0; // of points: without it the chip takes what is left over from before
	position = mul(float4(loveIn_VertexPosition, 0.0, 1.0), loveAll);
	uv = loveIn_VertexTexCoord;
	color = loveIn_VertexColor * loveColor;
}
)";

ShaderStage::ShaderStage(love::graphics::Graphics *gfx, StageType stage, const std::string &glsl, bool gles, const std::string &cachekey, bool standard)
	: love::graphics::ShaderStage(gfx, stage, glsl, gles, cachekey)
{
	if (stage == STAGE_VERTEX)
		checked(glsl);
	if (stage == STAGE_VERTEX && standard)
		return;
	std::unique_ptr<Source> s(new Source(glsl));
	varyings = s->varyings;
	attributes = s->attributes;
	if (stage == STAGE_VERTEX)
	{
		source = std::move(s);
		getVertex(3, 2);
		return;
	}
	code = s->getPixel();
	const Compiled &c = getCompiled("pixel", code, VCG_STAGE_FRAGMENT);
	programs[0] = c.program;
	uniforms = c.uniforms;
}

const void *ShaderStage::getPixel(bool clip)
{
	if (!programs[clip])
		programs[clip] = getCompiled("pixel", code, VCG_STAGE_FRAGMENT, clip ? "CLIP" : nullptr).program;
	return programs[clip];
}

const void *ShaderStage::getVertex(int position, int texcoord)
{
	if (!source)
		position = texcoord = 2;
	const void *&p = vertices[position * 10 + texcoord];
	if (!p)
	{
		const Compiled &c = getCompiled("vertex", source ? source->getVertex(position, texcoord) : STANDARD, VCG_STAGE_VERTEX);
		p = c.program;
		uniforms = c.uniforms;
	}
	return p;
}

int Shader::switches = 0;
const uint8 *Shader::constants = nullptr;

Shader::Shader(love::graphics::ShaderStage *vertex, love::graphics::ShaderStage *pixel)
	: love::graphics::Shader(vertex, pixel)
{
	// Both stages count them, see Source
	const auto &given = ((ShaderStage *) vertex)->varyings, &taken = ((ShaderStage *) pixel)->varyings;
	for (size_t i = 0; i < taken.size(); i++)
		if (i >= given.size() || !(given[i] == taken[i]))
			throw love::Exception("The vertex shader has to declare 'varying %s %s' in the same place as the pixel shader.", taken[i].type.c_str(),
				taken[i].name.c_str());
	addUniforms(((ShaderStage *) pixel)->uniforms);
	addUniforms(((ShaderStage *) vertex)->uniforms);
}

void Shader::addUniforms(const std::string &list)
{
	for (size_t at = 0; at < list.size();)
	{
		size_t end = std::min(list.find('\n', at), list.size());
		std::string line = list.substr(at, end - at);
		at = end + 1;
		char type[32], name[128];
		if (sscanf(line.c_str(), "%31s %127s", type, name) != 2 || !strncmp(name, "love", 4) || uniforms.count(name))
			continue;
		UniformInfo u;
		memset((void *) &u, 0, offsetof(UniformInfo, name));
		u.data = nullptr;
		u.textures = nullptr;
		u.name = name;
		u.textureType = TEXTURE_2D;
		const char *many = strchr(type, '[');
		u.count = many ? atoi(many + 1) : 1;
		int a = 1, b = 0;
		const char *digits = type + strcspn(type, "0123456789[");
		sscanf(digits, "%dx%d", &a, &b);
		if (!strncmp(type, "sampler", 7))
		{
			u.baseType = UNIFORM_SAMPLER;
			u.components = 1;
			a = 1;
		}
		else if (b > 0)
		{
			u.baseType = UNIFORM_MATRIX;
			u.matrix.columns = a;
			u.matrix.rows = b;
			a *= b;
		}
		else
		{
			u.baseType = !strncmp(type, "int", 3) ? UNIFORM_INT : !strncmp(type, "bool", 4) ? UNIFORM_BOOL : UNIFORM_FLOAT;
			u.components = a;
		}
		u.dataSize = sizeof(float) * a * u.count;
		u.data = calloc(1, u.dataSize);
		if (u.baseType == UNIFORM_SAMPLER)
			u.textures = new Texture *[u.count]();
		uniforms[u.name] = u;
		if (u.baseType != UNIFORM_SAMPLER)
			values[u.name].numbers.assign(a * u.count, 0.0f);
	}
}

Shader::~Shader()
{
	if (!programs.empty())
		device.sync();
	for (auto &p : programs)
	{
		vgxProgramFini(&p.second->vgx);
		delete p.second;
	}
	for (auto &p : uniforms)
	{
		UniformInfo &u = p.second;
		if (u.textures)
			for (int i = 0; i < u.count; i++)
				if (u.textures[i])
					u.textures[i]->release();
		delete[] u.textures;
		free(u.data);
	}
}

void Shader::attach()
{
	if (current == this)
		return;
	Graphics::flushStreamDrawsGlobal();
	current = this;
	switches++;
}

int Shader::getVertexAttributeIndex(const std::string &name)
{
	BuiltinVertexAttribute a;
	if (vertex::getConstant(name.c_str(), a))
		return (int) a;
	const auto &own = ((ShaderStage *) stages[ShaderStage::STAGE_VERTEX].get())->attributes;
	for (size_t i = 0; i < own.size(); i++)
		if (own[i].name == name)
			return ATTRIB_MAX_ENUM + (int) i;
	return -1;
}

const Shader::UniformInfo *Shader::getUniformInfo(const std::string &name) const
{
	auto it = uniforms.find(name);
	return it == uniforms.end() ? nullptr : &it->second;
}

const Shader::UniformInfo *Shader::getUniformInfo(BuiltinUniform builtin) const
{
	return builtin == BUILTIN_TEXTURE_MAIN ? getUniformInfo("MainTex") : nullptr;
}

void Shader::updateUniform(const UniformInfo *info, int)
{
	if (info->baseType == UNIFORM_SAMPLER)
		return;
	if (current == this)
		Graphics::flushStreamDrawsGlobal();
	Value &v = values[info->name];
	bool floats = info->baseType == UNIFORM_FLOAT || info->baseType == UNIFORM_MATRIX;
	if (floats)
		std::copy(info->floats, info->floats + v.numbers.size(), v.numbers.begin());
	else // whole numbers are floats in vcg's shaders
		std::copy(info->ints, info->ints + v.numbers.size(), v.numbers.begin());
	v.change = ++changes;
}

void Shader::sendTextures(const UniformInfo *info, Texture **textures, int count)
{
	if (info->baseType != UNIFORM_SAMPLER)
		return;
	if (current == this)
		Graphics::flushStreamDrawsGlobal();
	for (int i = 0; i < std::min(count, info->count); i++)
	{
		if (textures[i])
		{
			if (!textures[i]->isReadable())
				throw love::Exception("Textures with non-readable formats cannot be sampled from in a shader.");
			textures[i]->retain();
		}
		if (info->textures[i])
			info->textures[i]->release();
		info->textures[i] = textures[i];
	}
}

Shader::Program *Shader::getProgram(const Input &in, bool clip, Streams &streams)
{
	const vertex::Attributes &a = *in.attributes;
	ShaderStage *vertex = (ShaderStage *) stages[ShaderStage::STAGE_VERTEX].get(), *pixel = (ShaderStage *) stages[ShaderStage::STAGE_PIXEL].get();
	const int count = 3 + (int) vertex->attributes.size();
	const auto getIndex = [](int i) { return i < 3 ? i : ATTRIB_MAX_ENUM + i - 3; };

	static std::vector<uint32_t> next;
	next.clear();
	next.push_back(clip | in.index32 << 1);
	for (int i = 0; i < count; i++)
	{
		Stream s = {constants, 0};
		uint32_t what = 0;
		if (a.isEnabled(getIndex(i)))
		{
			const auto &at = a.attribs[getIndex(i)];
			const auto &b = in.buffers->info[at.bufferIndex];
			s.stride = a.bufferLayouts[at.bufferIndex].stride;
			s.memory = (const uint8 *) b.buffer->getHandle() + b.offset + in.skip * s.stride;
			what = 1 | at.type << 1 | at.components << 4 | at.offsetFromVertex << 8;
		}
		int k = 0;
		while (k < streams.count && (streams.list[k].memory != s.memory || streams.list[k].stride != s.stride))
			k++;
		if (k == VGX_MAX_STREAMS)
			throw love::Exception("The vertices of a mesh can come from at most %d buffers.", VGX_MAX_STREAMS);
		if (k == streams.count)
			streams.list[streams.count++] = s;
		next.push_back(what);
		next.push_back(k | s.stride << 8);
	}
	if (last && next == key)
		return last;
	key = next;
	auto found = programs.find(key);
	if (found != programs.end())
		return last = found->second;

	int numbers[] = {2, 2};
	for (int i = 0; i < 2; i++)
		if (a.isEnabled(i))
			numbers[i] = std::min(std::max((int) a.attribs[i].components, 2), 4);
	const SceGxmProgram *code = (const SceGxmProgram *) vertex->getVertex(numbers[0], numbers[1]);

	static const char *const NAMES[] = {"VertexPosition", "VertexTexCoord", "VertexColor"};
	std::vector<std::string> names(count); // vgx keeps the address until vgxProgramInit
	vgxVertexLayout layout;
	vgxVertexLayoutInit(&layout);
	layout.index32 = in.index32;
	for (int i = 0; i < count; i++)
	{
		names[i] = std::string("loveIn_") + (i < 3 ? NAMES[i] : vertex->attributes[i - 3].name.c_str());
		const SceGxmProgramParameter *wanted = sceGxmProgramFindParameterByName(code, names[i].c_str());
		if (!wanted) // the shader does nothing with it
			continue;
		const int most = sceGxmProgramParameterGetComponentCount(wanted);
		const int stream = key[i * 2 + 2] & 255;
		if (!key[i * 2 + 1])
		{
			vgxVertexLayoutAdd(&layout, stream, names[i].c_str(), SCE_GXM_ATTRIBUTE_FORMAT_F32, most, i == ATTRIB_COLOR ? 4 * sizeof(float) : 0);
			continue;
		}
		const auto &at = a.attribs[getIndex(i)];
		vgxVertexLayoutAdd(&layout, stream, names[i].c_str(), at.type == vertex::DATA_UNORM8 ? SCE_GXM_ATTRIBUTE_FORMAT_U8N
			: at.type == vertex::DATA_UNORM16 ? SCE_GXM_ATTRIBUTE_FORMAT_U16N : SCE_GXM_ATTRIBUTE_FORMAT_F32, std::min(most, (int) at.components), at.offsetFromVertex);
	}
	for (int k = 0; k < streams.count; k++)
		vgxVertexLayoutSetStride(&layout, k, streams.list[k].stride);
	std::unique_ptr<Program> made(new Program);
	Program *p = made.get();
	int error = vgxProgramInit(&p->vgx, code, (const SceGxmProgram *) pixel->getPixel(clip), &layout);
	if (error < 0)
		throw love::Exception("The graphics chip does not take the shader (%08x).", error);

	const auto find = [&](Fixed &f, vgxStage stage, const char *name) { f.there = vgxProgramGetUniform(&p->vgx, stage, name, &f.at) == 0; };
	find(p->all, VGX_STAGE_VERTEX, "loveAll");
	find(p->transform, VGX_STAGE_VERTEX, "loveTransform");
	find(p->projection, VGX_STAGE_VERTEX, "loveProjection");
	find(p->color, VGX_STAGE_VERTEX, "loveColor");
	find(p->scissor, VGX_STAGE_FRAGMENT, "loveScissor");
	find(p->screen, VGX_STAGE_FRAGMENT, "love_ScreenSize");
	bool first = programs.empty(); // the units are the same for all: those of the order in the source
	for (const auto &u : uniforms)
	{
		vgxUniform at;
		if (u.second.baseType == UNIFORM_SAMPLER)
		{
			int unit = first ? vgxProgramGetSampler(&p->vgx, u.first.c_str()) : -1;
			if (unit >= 0 && u.first == "MainTex")
				mainUnit = unit;
			else if (unit >= 0)
				samplers.push_back({&u.second, unit});
			continue;
		}
		for (vgxStage stage : {VGX_STAGE_VERTEX, VGX_STAGE_FRAGMENT})
			if (vgxProgramGetUniform(&p->vgx, stage, u.first.c_str(), &at) == 0)
				p->uniforms.push_back({&values[u.first], at, 0});
	}
	return last = programs[key] = made.release();
}

static const vgxTexture *getPicture(Texture *t)
{
	static vgxTexture *white;
	if (t)
	{
		Picture *p = (Picture *) t->getHandle();
		p->used = device.now;
		return p->texture;
	}
	if (!white)
	{
		white = device.newTexture(1, 1, SCE_GXM_TEXTURE_FORMAT_U8U8U8U8_ABGR, VGX_TEX_LINEAR);
		memset(white->data, 255, white->stride);
	}
	return white;
}

void Shader::prepare(const Input &in, const Matrices &m, const float *color, const float *scissor, bool clip, Texture *texture, float w, float h)
{
	if (!constants)
	{
		float *c = (float *) device.alloc(VGX_MEM_RAM, 8 * sizeof(float));
		for (int i = 0; i < 8; i++)
			c[i] = i < 4 ? 0.0f : 1.0f;
		constants = (const uint8 *) c;
	}
	Streams streams;
	Program *p = getProgram(in, clip, streams);
	vgxBindProgram(&p->vgx);
	for (int i = 0; i < streams.count; i++)
		vgxBindVertexBuffer(i, streams.list[i].memory);

	const float size[] = {w, h, 1.0f, 0.0f};
	const auto set = [p](const Fixed &f, int count, const float *v) { if (f.there) vgxProgramSetUniformF(&p->vgx, f.at, 0, count, v); };
	set(p->all, 16, m.all);
	set(p->transform, 16, m.transform);
	set(p->projection, 16, m.projection);
	set(p->color, 4, color);
	set(p->screen, 4, size);
	if (clip)
		set(p->scissor, 4, scissor);
	if (p->seen != changes)
	{
		p->seen = changes;
		for (Place &u : p->uniforms)
			if (u.seen != u.value->change)
			{
				u.seen = u.value->change;
				vgxProgramSetUniformF(&p->vgx, u.at, 0, u.value->numbers.size(), u.value->numbers.data());
			}
	}
	if (mainUnit >= 0)
		vgxBindTexture(mainUnit, getPicture(texture));
	for (const auto &s : samplers)
		vgxBindTexture(s.second, getPicture(s.first->textures[0]));
}

} // vgx
} // graphics
} // love
