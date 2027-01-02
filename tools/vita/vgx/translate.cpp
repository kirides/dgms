// GLSL and Cg differ in little more than names, as far as the shaders of LÖVE go. What is more than a name:
// - `matrix * vector`: Cg has a function for it, and that gets the matrices the way they lie in memory, as mul(vector, matrix).
// - `varying` and `attribute`: what main() gets and gives. Here they are variables that main() reads or fills.
#include "translate.h"
#include <ctype.h>
#include <set>

namespace love
{
namespace graphics
{
namespace vgx
{

static const char HEAD[] = R"(
#define lowp
#define mediump
#define highp
#define LOVE_HIGHP_OR_MEDIUMP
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
)";
static const char PIXEL_HEAD[] = R"(
#define PIXEL PIXEL
uniform sampler2D MainTex;
uniform float4 love_ScreenSize;
uniform float4 loveScissor;
#line 1
)";
// The chip itself only cuts at its tiles of 32 px. (Vertex shaders could give the distance to each edge, but Vita3K ignores that.)
static const char PIXEL_MAIN[] = R"({
#ifdef CLIP
	if (lovePixel.x < loveScissor.x || lovePixel.y < loveScissor.y || lovePixel.x >= loveScissor.z || lovePixel.y >= loveScissor.w) discard;
#endif
)";
static const char VERTEX_HEAD[] = R"(
#define VERTEX VERTEX
uniform float4x4 loveAll;
uniform float4x4 loveTransform;
uniform float4x4 loveProjection;
uniform float4 loveColor;
#define TransformProjectionMatrix loveAll
#define TransformMatrix loveTransform
#define ProjectionMatrix loveProjection
static float4 VertexPosition;
static float4 VertexTexCoord;
static float4 VertexColor;
static float4 ConstantColor;
static float4 VaryingTexCoord;
static float4 VaryingColor;
#line 1
)";

// What LÖVE draws with if a shader has no `position`
const char STANDARD[] = R"(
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

static bool isLetter(char c) { return isalnum((unsigned char) c) || c == '_'; }

// The word that begins at `at`, empty if none does
static std::string getWord(const std::string &s, size_t at)
{
	size_t end = at;
	if (at < s.size() && !isdigit((unsigned char) s[at]) && (at == 0 || !isLetter(s[at - 1])))
		while (end < s.size() && isLetter(s[end]))
			end++;
	return s.substr(at, end - at);
}

static size_t skipSpace(const std::string &s, size_t at)
{
	while (at < s.size() && isspace((unsigned char) s[at]))
		at++;
	return at;
}

// Lines stay where they are, for the messages of the compiler
static std::string withoutComments(std::string s)
{
	for (size_t i = 0; i + 1 < s.size(); i++)
	{
		if (s[i] != '/' || (s[i + 1] != '/' && s[i + 1] != '*'))
			continue;
		size_t end = s[i + 1] == '/' ? s.find('\n', i) : s.find("*/", i + 2);
		end = end == std::string::npos ? s.size() : s[i + 1] == '/' ? end : end + 2;
		for (; i < end; i++)
			if (s[i] != '\n')
				s[i] = ' ';
		i--;
	}
	return s;
}

// "varying highp vec2 a, b;" becomes "static highp vec2 a, b;" and two variables
static std::string withoutStorage(const std::string &s, const char *storage, std::vector<Source::Variable> &out)
{
	std::string result;
	for (size_t i = 0; i < s.size();)
	{
		std::string word = getWord(s, i);
		if (word != storage)
		{
			size_t n = word.empty() ? 1 : word.size();
			result.append(s, i, n);
			i += n;
			continue;
		}
		i += word.size();
		// The names stand last, the type before the first of them
		std::vector<std::string> words;
		size_t names = 1;
		for (size_t k = i; k < s.size() && s[k] != ';'; k++)
		{
			std::string w = getWord(s, k);
			if (!w.empty())
			{
				words.push_back(w);
				k += w.size() - 1;
			}
			else if (s[k] == ',')
				names++;
		}
		for (size_t k = 0; k < names && words.size() > names; k++)
			out.push_back({words[words.size() - names - 1], words[words.size() - names + k]});
		result += "static";
	}
	return result;
}

// The end of what a `*` takes: a name, a call, a number or something in brackets, and what follows it with a dot or in square brackets
static size_t getOperandEnd(const std::string &s, size_t at)
{
	for (bool first = true; at < s.size(); first = false)
	{
		size_t next = skipSpace(s, at);
		char c = next < s.size() ? s[next] : 0;
		if (c == '(' || c == '[')
		{
			int depth = 0;
			at = next;
			do
			{
				depth += s[at] == '(' || s[at] == '[';
				depth -= s[at] == ')' || s[at] == ']';
				at++;
			} while (depth > 0 && at < s.size());
		}
		else if (c == '.' || (first && isLetter(c)))
			for (at = next + 1; at < s.size() && isLetter(s[at]);)
				at++;
		else
			break;
	}
	return at;
}

static std::string withProducts(const std::string &s, const std::set<std::string> &matrices)
{
	std::string result;
	for (size_t i = 0; i < s.size();)
	{
		std::string word = getWord(s, i);
		size_t star = skipSpace(s, i + word.size());
		if (!word.empty() && matrices.count(word) && star + 1 < s.size() && s[star] == '*' && s[star + 1] != '=')
		{
			size_t from = skipSpace(s, star + 1), to = getOperandEnd(s, from);
			result += "mul(" + withProducts(s.substr(from, to - from), matrices) + ", " + word + ")";
			i = to;
			continue;
		}
		size_t n = word.empty() ? 1 : word.size();
		result.append(s, i, n);
		i += n;
	}
	return result;
}

static std::set<std::string> getMatrices(const std::string &s)
{
	std::set<std::string> names = {"TransformMatrix", "ProjectionMatrix", "TransformProjectionMatrix"};
	for (size_t i = 0; i < s.size(); i++)
	{
		std::string word = getWord(s, i);
		if (word == "mat2" || word == "mat3" || word == "mat4")
		{
			std::string name = getWord(s, skipSpace(s, i + word.size()));
			if (!name.empty())
				names.insert(name);
		}
		if (!word.empty())
			i += word.size() - 1;
	}
	return names;
}

Source::Source(const std::string &glsl)
{
	// LÖVE's own part comes first, and ends in a #line
	size_t at = glsl.rfind("\n#line ");
	at = at == std::string::npos ? 0 : glsl.find('\n', at + 1) + 1;
	code = withoutComments(glsl.substr(at));
	code = withoutStorage(code, "varying", varyings);
	code = withoutStorage(code, "attribute", attributes);
	code = withProducts(code, getMatrices(code));
}

std::string Source::getPixel() const
{
	std::string s = HEAD + std::string(PIXEL_HEAD) + code + "\nfloat4 main(float2 loveUv : TEXCOORD0, float4 loveTint : TEXCOORD1, ";
	for (size_t i = 0; i < varyings.size(); i++)
		s += varyings[i].type + " loveIn_" + varyings[i].name + " : TEXCOORD" + std::to_string(i + 2) + ", ";
	s += std::string("float4 lovePixel : WPOS) : COLOR\n") + PIXEL_MAIN;
	for (const Variable &v : varyings)
		s += "\t" + v.name + " = loveIn_" + v.name + ";\n";
	return s + "\treturn effect(loveTint, MainTex, loveUv, lovePixel.xy);\n}\n";
}

std::string Source::getVertex(int position, int texcoord) const
{
	static const char *const FILL[] = {"", ", 0.0, 0.0, 1.0)", ", 0.0, 1.0)", ", 1.0)", ")"};
	const std::string p = std::to_string(position), t = std::to_string(texcoord);
	std::string s = HEAD + std::string(VERTEX_HEAD) + code + "\nvoid main(float" + p + " loveIn_VertexPosition, float" + t
		+ " loveIn_VertexTexCoord, float4 loveIn_VertexColor,";
	for (const Variable &v : attributes)
		s += " " + v.type + " loveIn_" + v.name + ",";
	s += "\n\tout float4 lovePosition : POSITION, out float2 loveUv : TEXCOORD0, out float4 loveTint : TEXCOORD1, ";
	for (size_t i = 0; i < varyings.size(); i++)
		s += "out " + varyings[i].type + " loveOut_" + varyings[i].name + " : TEXCOORD" + std::to_string(i + 2) + ", ";
	s += "out float loveSize : PSIZE)\n{\n"
		"\tVertexPosition = float4(loveIn_VertexPosition" + std::string(FILL[position]) + ";\n"
		"\tVertexTexCoord = float4(loveIn_VertexTexCoord" + FILL[texcoord] + ";\n"
		"\tVertexColor = loveIn_VertexColor;\n\tConstantColor = loveColor;\n"
		"\tVaryingTexCoord = VertexTexCoord;\n\tVaryingColor = VertexColor * ConstantColor;\n";
	for (const Variable &v : attributes)
		s += "\t" + v.name + " = loveIn_" + v.name + ";\n";
	s += "\tlovePosition = position(loveAll, VertexPosition);\n"
		"\tloveUv = VaryingTexCoord.xy;\n\tloveTint = VaryingColor;\n";
	for (const Variable &v : varyings)
		s += "\tloveOut_" + v.name + " = " + v.name + ";\n";
	return s + "\tloveSize = 1.0;\n}\n"; // of points: without it the chip takes what is left over from before
}

} // vgx
} // graphics
} // love
