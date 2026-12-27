#include "shader.h"
#include "resources.h"
#include "graphics/Graphics.h"
#include <algorithm>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
extern "C"
{
#include "libvcg.h"
}

// ShaderStage.cpp asks which shaders come compiled (shaders.cpp): with VitaGX none do
bool vita_knowsShader(const char *, size_t) { return false; }

namespace love
{
namespace graphics
{
namespace vgx
{

// GLSL and Cg differ in little more than names, as far as pixel shaders of LÖVE go
static const char PIXEL_HEAD[] = R"(
#define lowp
#define mediump
#define highp
#define LOVE_HIGHP_OR_MEDIUMP
#define PIXEL PIXEL
#define number float
#define Image sampler2D
#define extern uniform
#define vec2 float2
#define vec3 float3
#define vec4 float4
#define mat2 float2x2
#define mat3 float3x3
#define mat4 float4x4
#define mix lerp
#define fract frac
#define inversesqrt rsqrt
#define mod(a, b) ((a) - (b) * floor((a) / (b)))
#define Texel tex2D
#define texture2D tex2D
uniform sampler2D MainTex;
uniform float4 love_ScreenSize;
uniform float4 loveScissor;
#line 1
)";
// The chip itself only cuts at its tiles of 32 px. (Vertex shaders could give the distance to each edge, but Vita3K ignores that.)
static const char PIXEL_MAIN[] = R"(
float4 main(float2 loveUv : TEXCOORD0, float4 loveColor : TEXCOORD1, float4 lovePixel : WPOS) : COLOR
{
#ifdef CLIP
	if (lovePixel.x < loveScissor.x || lovePixel.y < loveScissor.y || lovePixel.x >= loveScissor.z || lovePixel.y >= loveScissor.w) discard;
#endif
	return effect(loveColor, MainTex, loveUv, lovePixel.xy);
}
)";

static const char VERTEX[] = R"(
uniform float4x4 Transform;
uniform float4 Color;
void main(float2 VertexPosition, float2 VertexTexCoord, float4 VertexColor,
	out float4 position : POSITION, out float2 uv : TEXCOORD0, out float4 color : TEXCOORD1, out float size : PSIZE)
{
	size = 1.0; // of points: without it the chip takes what is left over from before
	position = mul(float4(VertexPosition, 0.0, 1.0), Transform);
	uv = VertexTexCoord;
	color = VertexColor * Color;
}
)";

static void *compile(const char *name, const std::string &source, vcgStage stage, const char *define = nullptr, std::string *uniforms = nullptr)
{
	static char params[2048];
	char log[512];
	void *gxp = nullptr;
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
	if (vcgCompile(source.c_str(), &o, &gxp, nullptr, log, sizeof(log)) < 0)
		throw love::Exception("Cannot compile %s shader code:\n%s", name, log);
	if (uniforms)
		*uniforms = params;
	return gxp;
}

ShaderStage::ShaderStage(love::graphics::Graphics *gfx, StageType stage, const std::string &source, bool gles, const std::string &cachekey)
	: love::graphics::ShaderStage(gfx, stage, source, gles, cachekey)
{
	if (stage != STAGE_PIXEL)
		return;
	// LÖVE's own part comes first, and ends in a #line
	size_t at = source.rfind("\n#line ");
	at = at == std::string::npos ? 0 : source.find('\n', at + 1);
	code = PIXEL_HEAD + source.substr(at + 1) + PIXEL_MAIN;
	program = compile("pixel", code, VCG_STAGE_FRAGMENT, nullptr, &uniforms);
}

void *ShaderStage::getClipped()
{
	if (!clipped)
		clipped = compile("pixel", code, VCG_STAGE_FRAGMENT, "CLIP");
	return clipped;
}

ShaderStage::~ShaderStage()
{
	vcgFree(program);
	vcgFree(clipped);
}

int Shader::switches = 0;

Shader::Shader(love::graphics::ShaderStage *vertex, love::graphics::ShaderStage *pixel)
	: love::graphics::Shader(vertex, pixel)
{
	const std::string &list = ((ShaderStage *) pixel)->uniforms;
	for (size_t at = 0; at < list.size();)
	{
		size_t end = std::min(list.find('\n', at), list.size());
		std::string line = list.substr(at, end - at);
		at = end + 1;
		char type[32], name[128];
		if (sscanf(line.c_str(), "%31s %127s", type, name) != 2 || !strncmp(name, "love", 4))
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
			values[u.name].assign(a * u.count, 0.0f);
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
	vertex::Attributes unused;
	BuiltinVertexAttribute a;
	return vertex::getConstant(name.c_str(), a) ? (int) a : -1;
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
	std::vector<float> &to = values[info->name];
	bool floats = info->baseType == UNIFORM_FLOAT || info->baseType == UNIFORM_MATRIX;
	for (size_t i = 0; i < to.size(); i++)
		to[i] = floats ? info->floats[i] : info->ints[i]; // whole numbers are floats in vcg's shaders
	changes++;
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

static const char *const NAMES[] = {"VertexPosition", "VertexTexCoord", "VertexColor"};
static const int WANTED[] = {2, 2, 4}; // numbers of each that the vertex shader takes

// streams: for each of the three, which of the draw's buffers is behind its stream, -1 for none
Shader::Program *Shader::getProgram(const Input &in, bool clip, int streams[3])
{
	const vertex::Attributes &a = *in.attributes;
	std::vector<uint32_t> key;
	key.reserve(7);
	key.push_back(clip | in.index32 << 1);
	for (int i = 0; i < 3; i++)
	{
		streams[i] = -1;
		if (!a.isEnabled(i))
		{
			key.push_back(0);
			key.push_back(0);
			continue;
		}
		const auto &at = a.attribs[i];
		streams[i] = at.bufferIndex;
		key.push_back(1 | at.type << 1 | at.components << 4 | at.offsetFromVertex << 8);
		key.push_back(a.bufferLayouts[at.bufferIndex].stride);
	}
	auto found = programs.find(key);
	if (found != programs.end())
		return found->second;

	static void *vertexProgram;
	if (!vertexProgram)
		vertexProgram = compile("vertex", VERTEX, VCG_STAGE_VERTEX);
	ShaderStage *pixel = (ShaderStage *) stages[ShaderStage::STAGE_PIXEL].get();

	vgxVertexLayout layout;
	vgxVertexLayoutInit(&layout);
	layout.index32 = in.index32;
	for (int i = 0; i < 3; i++)
	{
		SceGxmAttributeFormat format = SCE_GXM_ATTRIBUTE_FORMAT_F32;
		int components = WANTED[i], offset = 0, stride = 0;
		if (streams[i] >= 0)
		{
			const auto &at = a.attribs[i];
			format = at.type == vertex::DATA_UNORM8 ? SCE_GXM_ATTRIBUTE_FORMAT_U8N
				: at.type == vertex::DATA_UNORM16 ? SCE_GXM_ATTRIBUTE_FORMAT_U16N : SCE_GXM_ATTRIBUTE_FORMAT_F32;
			components = std::min(components, (int) at.components);
			offset = at.offsetFromVertex;
			stride = a.bufferLayouts[at.bufferIndex].stride;
		}
		vgxVertexLayoutAdd(&layout, i, NAMES[i], format, components, offset);
		vgxVertexLayoutSetStride(&layout, i, stride);
	}
	Program *p = new Program;
	int error = vgxProgramInit(&p->vgx, (const SceGxmProgram *) vertexProgram,
		(const SceGxmProgram *) (clip ? pixel->getClipped() : (void *) pixel->getHandle()), &layout);
	if (error < 0)
	{
		delete p;
		throw love::Exception("The graphics chip does not take the shader (%08x).", error);
	}
	vgxProgramGetUniform(&p->vgx, VGX_STAGE_VERTEX, "Transform", &p->transform);
	vgxProgramGetUniform(&p->vgx, VGX_STAGE_VERTEX, "Color", &p->color);
	if (clip)
		vgxProgramGetUniform(&p->vgx, VGX_STAGE_FRAGMENT, "loveScissor", &p->scissor);
	p->hasScreen = vgxProgramGetUniform(&p->vgx, VGX_STAGE_FRAGMENT, "love_ScreenSize", &p->screen) == 0;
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
		}
		else if (vgxProgramGetUniform(&p->vgx, VGX_STAGE_FRAGMENT, u.first.c_str(), &at) == 0)
			p->uniforms.push_back({&values[u.first], at});
	}
	return programs[key] = p;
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

void Shader::prepare(const Input &in, const float *transform, const float *color, const float *scissor, bool clip, Texture *texture, float w, float h)
{
	int streams[3];
	Program *p = getProgram(in, clip, streams);
	vgxBindProgram(&p->vgx);

	static float *constant; // no place in a texture, and white
	if (!constant)
	{
		constant = (float *) device.alloc(VGX_MEM_RAM, 8 * sizeof(float));
		for (int i = 0; i < 8; i++)
			constant[i] = i < 4 ? 0.0f : 1.0f;
	}
	for (int i = 0; i < 3; i++)
	{
		if (streams[i] < 0)
		{
			vgxBindVertexBuffer(i, constant + (i == 2 ? 4 : 0));
			continue;
		}
		const auto &b = in.buffers->info[streams[i]];
		vgxBindVertexBuffer(i, (const uint8 *) b.buffer->getHandle() + b.offset + in.skip * in.attributes->bufferLayouts[streams[i]].stride);
	}

	vgxProgramSetUniformF(&p->vgx, p->transform, 0, 16, transform);
	vgxProgramSetUniformF(&p->vgx, p->color, 0, 4, color);
	if (clip)
		vgxProgramSetUniformF(&p->vgx, p->scissor, 0, 4, scissor);
	if (p->hasScreen)
	{
		float size[] = {w, h, 1.0f, 0.0f};
		vgxProgramSetUniformF(&p->vgx, p->screen, 0, 4, size);
	}
	if (p->seen != changes)
	{
		p->seen = changes;
		for (const auto &u : p->uniforms)
			vgxProgramSetUniformF(&p->vgx, u.second, 0, u.first->size(), u.first->data());
	}
	if (mainUnit >= 0)
		vgxBindTexture(mainUnit, getPicture(texture));
	for (const auto &s : samplers)
		vgxBindTexture(s.second, getPicture(s.first->textures[0]));
}

} // vgx
} // graphics
} // love
