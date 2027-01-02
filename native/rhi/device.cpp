#include "rhi/rhi.h"

namespace dgms::rhi {

std::unique_ptr<Device> gather(std::unique_ptr<Device> d); // gather.cpp
std::unique_ptr<Device> openNone(); // draws nothing
#ifdef DGMS_GL
std::unique_ptr<Device> openGl(bool es, const Window &w, std::string &error);
#endif
#ifdef DGMS_GXM
std::unique_ptr<Device> openGxm(std::string &error);
#endif

const FormatInfo &info(Format f)
{
	static const FormatInfo all[] = {{"none", 0, 1, false}, {"r8", 1, 1, false}, {"rg8", 2, 1, false}, {"rgba8", 4, 1, false}, {"rgb5a1", 2, 1, false}, {"rgb10a2", 4, 1, false}, {"rg11b10f", 4, 1, false}, {"rgba16f", 8, 1, false}, {"DXT1", 8, 4, false}, {"DXT5", 16, 4, false}, {"BC7", 16, 4, false}, {"ETC1", 8, 4, false}, {"ETC2rgb", 8, 4, false}, {"ETC2rgba", 16, 4, false}, {"ASTC4x4", 16, 4, false}, {"ASTC6x6", 16, 6, false}, {"ASTC8x8", 16, 8, false}, {"depth16", 2, 1, true}, {"depth24", 4, 1, true}, {"depth24stencil8", 4, 1, true}, {"depth32f", 4, 1, true}};
	static_assert(sizeof(all) / sizeof(all[0]) == size_t(Format::count));
	return all[size_t(f)];
}

int place(const std::string &name)
{
	static std::vector<std::string> all = {"VertexPosition", "VertexTexCoord", "VertexColor", "ConstantColor"};
	for (size_t i = 0; i < all.size(); i++)
		if (all[i] == name) return int(i);
	if (all.size() == size_t(PLACES)) all.pop_back(); // more names than the game has: the last ones share a number
	all.push_back(name);
	return int(all.size() - 1);
}

size_t bytesOf(Format f, int w, int h)
{
	const FormatInfo &i = info(f);
	return size_t((w + i.block - 1) / i.block) * size_t((h + i.block - 1) / i.block) * i.bytes;
}

std::unique_ptr<Device> open(Api api, [[maybe_unused]] const Window &w, std::string &error)
{
	switch (api) {
	case Api::none: return openNone();
#ifdef DGMS_GL
	case Api::gl: return gather(openGl(false, w, error));
	case Api::gles: return gather(openGl(true, w, error));
#endif
#ifdef DGMS_GXM
	case Api::gxm: return openGxm(error); // not gathered: what is drawn goes straight into memory the chip reads
#endif
	default: error = "this build has no such backend"; return nullptr;
	}
}

} // namespace dgms::rhi
