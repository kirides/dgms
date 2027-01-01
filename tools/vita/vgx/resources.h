// Vertices, indices and pictures of LÖVE in the memory of the graphics chip
#pragma once
#include "device.h"
#include "graphics/Buffer.h"
#include "graphics/Canvas.h"
#include "graphics/Image.h"
#include "graphics/StreamBuffer.h"

namespace love
{
namespace graphics
{
namespace vgx
{

// Its content is kept in ordinary memory. When it changes while the chip reads it, the next draws get another copy.
class Buffer final : public love::graphics::Buffer
{
public:
	Buffer(size_t size, const void *data, BufferType type, vertex::Usage usage, uint32 mapflags);
	virtual ~Buffer();
	void *map() override;
	void unmap() override;
	void setMappedRangeModified(size_t offset, size_t size) override;
	void fill(size_t offset, size_t size, const void *data) override;
	void copyTo(size_t offset, size_t size, love::graphics::Buffer *other, size_t otheroffset) override;
	ptrdiff_t getHandle() const override; // the address; whoever asks draws with it

private:
	struct Copy { uint8 *memory; mutable uint32_t used; };
	void upload(size_t offset, size_t size);
	std::vector<Copy> copies;
	size_t current = 0;
	uint8 *content;
	size_t from, to; // what changed since map
};

class StreamBuffer final : public love::graphics::StreamBuffer
{
public:
	StreamBuffer(BufferType type, size_t size);
	virtual ~StreamBuffer();
	MapInfo map(size_t minsize) override;
	size_t unmap(size_t usedsize) override;
	void markUsed(size_t usedsize) override;
	void nextFrame() override;
	ptrdiff_t getHandle() const override { return (ptrdiff_t) memory[slot]; }

private:
	uint8 *memory[2]; // for this frame and the last one
	int slot = 0;
};

// What the handle of a texture points to
struct Picture
{
	vgxTexture *texture = nullptr;
	uint32_t used = 0;
};

class Image final : public love::graphics::Image
{
public:
	Image(const Slices &data, const Settings &settings);
	Image(TextureType textype, PixelFormat format, int width, int height, int slices, const Settings &settings);
	virtual ~Image();
	ptrdiff_t getHandle() const override { return (ptrdiff_t) &picture; }
	void setFilter(const Texture::Filter &f) override;
	bool setWrap(const Texture::Wrap &w) override;
	bool setMipmapSharpness(float) override { return false; }

	static bool getFormat(PixelFormat format, SceGxmTextureFormat &out);

private:
	void create();
	void uploadByteData(PixelFormat pixelformat, const void *data, size_t size, int level, int slice, const Rect &r) override;
	void generateMipmaps() override;
	void applyState();
	Picture picture;
};

// One for depths is only a wish: the chip has them in the render target of the picture (Device::Target)
class Canvas final : public love::graphics::Canvas
{
public:
	Canvas(const Settings &settings);
	virtual ~Canvas();
	ptrdiff_t getHandle() const override { return (ptrdiff_t) &picture; }
	ptrdiff_t getRenderTargetHandle() const override { return (ptrdiff_t) &target; }
	void setFilter(const Texture::Filter &f) override;
	bool setWrap(const Texture::Wrap &w) override;
	bool setMipmapSharpness(float) override { return false; }
	love::image::ImageData *newImageData(love::image::Image *module, int slice, int mipmap, const Rect &rect) override;
	void generateMipmaps() override {}
	int getMSAA() const override { return target.msaa; }

private:
	Picture picture;
	Device::Target target;
};

} // vgx
} // graphics
} // love
