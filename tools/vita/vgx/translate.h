// Makes Cg for VitaGX's compiler vcg out of the GLSL of LÖVE's shaders
#pragma once
#include <string>
#include <vector>

namespace love
{
namespace graphics
{
namespace vgx
{

// Cg of the vertex shader LÖVE draws with if there is no other
extern const char STANDARD[];

// The code of a shader without LÖVE's part, nearly Cg
struct Source
{
	struct Variable
	{
		std::string type, name;
		bool operator==(const Variable &v) const { return type == v.type && name == v.name; }
	};
	std::string code;
	std::vector<Variable> varyings, attributes;

	Source(const std::string &glsl);
	std::string getPixel() const;
	// How many numbers the vertices have for their position and their place in the texture. Of its own attributes each is called loveIn_NAME
	std::string getVertex(int position, int texcoord) const;
};

} // vgx
} // graphics
} // love
