#include "resources.h"
#include "graphics/Graphics.h"
#include "image/Image.h"
#include "image/ImageData.h"
#include <algorithm>
#include <stdlib.h>
#include <string.h>

namespace love
{
namespace graphics
{
namespace vgx
{

// Buffer -----------------------------------------------------------------------------------------------------------------------------------------
Buffer::Buffer(size_t size, const void *data, BufferType type, vertex::Usage usage, uint32 mapflags)
	: love::graphics::Buffer(size, type, usage, mapflags)
	, content((uint8 *) calloc(1, size))
	, from(size)
	, to(0)
{
	if (!content)
		throw love::Exception("Out of memory.");
	if (data)
		memcpy(content, data, size);
	try
	{
		upload(0, size);
	}
	catch (love::Exception &)
	{
		free(content);
		throw;
	}
}

Buffer::~Buffer()
{
	for (const Copy &c : copies)
		device.drop(c.memory);
	free(content);
}

void Buffer::upload(size_t offset, size_t count)
{
	if (copies.empty() || device.busy(copies[current].used))
	{
		size_t i = 0;
		while (i < copies.size() && device.busy(copies[i].used))
			i++;
		if (i == copies.size())
			copies.push_back({(uint8 *) device.alloc(VGX_MEM_RAM, size), 0});
		current = i;
		offset = 0;
		count = size;
	}
	memcpy(copies[current].memory + offset, content + offset, count);
}

ptrdiff_t Buffer::getHandle() const
{
	copies[current].used = device.now;
	return (ptrdiff_t) copies[current].memory;
}

void *Buffer::map()
{
	if (is_mapped) // LÖVE does this for each vertex it sets
		return content;
	is_mapped = true;
	from = size;
	to = 0;
	return content;
}

void Buffer::unmap()
{
	if (!is_mapped)
		return;
	is_mapped = false;
	if (!(map_flags & MAP_EXPLICIT_RANGE_MODIFY))
		upload(0, size);
	else if (from < to)
		upload(from, to - from);
}

void Buffer::setMappedRangeModified(size_t offset, size_t count)
{
	from = std::min(from, offset);
	to = std::max(to, count < size - offset ? offset + count : size);
}

void Buffer::fill(size_t offset, size_t count, const void *data)
{
	memcpy(content + offset, data, count);
	if (is_mapped)
		setMappedRangeModified(offset, count);
	else
		upload(offset, count);
}

void Buffer::copyTo(size_t offset, size_t count, love::graphics::Buffer *other, size_t otheroffset)
{
	other->fill(otheroffset, count, content + offset);
}

// StreamBuffer -----------------------------------------------------------------------------------------------------------------------------------
StreamBuffer::StreamBuffer(BufferType type, size_t size)
	: love::graphics::StreamBuffer(type, size)
{
	for (uint8 *&m : memory)
		m = (uint8 *) device.alloc(VGX_MEM_RAM, size);
}

StreamBuffer::~StreamBuffer()
{
	for (uint8 *m : memory)
		device.drop(m);
}

StreamBuffer::MapInfo StreamBuffer::map(size_t)
{
	return MapInfo(memory[slot] + frameGPUReadOffset, bufferSize - frameGPUReadOffset);
}

size_t StreamBuffer::unmap(size_t)
{
	return frameGPUReadOffset;
}

void StreamBuffer::markUsed(size_t usedsize)
{
	frameGPUReadOffset += usedsize;
	// LÖVE makes a larger one when it is full. While a lot is drawn without showing a frame, as in loading, that would never end.
	const size_t LARGE = mode == BUFFER_INDEX ? 1024 * 1024 : 4 * 1024 * 1024;
	if (bufferSize >= LARGE && frameGPUReadOffset > bufferSize / 4 * 3)
	{
		device.sync();
		frameGPUReadOffset = 0;
	}
}

void StreamBuffer::nextFrame()
{
	slot ^= 1;
	frameGPUReadOffset = 0;
}

// Pictures ---------------------------------------------------------------------------------------------------------------------------------------
static SceGxmTextureFilter getFilter(Texture::FilterMode f)
{
	return f == Texture::FILTER_NEAREST ? SCE_GXM_TEXTURE_FILTER_POINT : SCE_GXM_TEXTURE_FILTER_LINEAR;
}

static SceGxmTextureAddrMode getWrapMode(Texture::WrapMode w)
{
	return w == Texture::WRAP_REPEAT ? SCE_GXM_TEXTURE_ADDR_REPEAT
		: w == Texture::WRAP_MIRRORED_REPEAT ? SCE_GXM_TEXTURE_ADDR_MIRROR : SCE_GXM_TEXTURE_ADDR_CLAMP;
}

static void apply(vgxTexture *t, const Texture::Filter &f, const Texture::Wrap &w)
{
	vgxTextureSetFilter(t, getFilter(f.mag), getFilter(f.min));
	vgxTextureSetWrap(t, getWrapMode(w.s), getWrapMode(w.t));
	if (t->mipCount > 1)
		vgxTextureSetLod(t, f.mipmap == Texture::FILTER_LINEAR ? SCE_GXM_TEXTURE_MIP_FILTER_ENABLED : SCE_GXM_TEXTURE_MIP_FILTER_DISABLED,
			f.mipmap == Texture::FILTER_NONE ? -4.0f : 0.0f);
}

bool Image::getFormat(PixelFormat format, SceGxmTextureFormat &out)
{
	switch (format)
	{
	case PIXELFORMAT_NORMAL:
	case PIXELFORMAT_RGBA8: out = SCE_GXM_TEXTURE_FORMAT_U8U8U8U8_ABGR; return true;
	case PIXELFORMAT_R8: out = SCE_GXM_TEXTURE_FORMAT_U8_1RRR; return true;
	case PIXELFORMAT_RG8: out = SCE_GXM_TEXTURE_FORMAT_U8U8_00GR; return true;
	case PIXELFORMAT_LA8: out = SCE_GXM_TEXTURE_FORMAT_U8U8_GRRR; return true;
	case PIXELFORMAT_RGB5A1: out = SCE_GXM_TEXTURE_FORMAT_U5U5U5U1_RGBA; return true;
	case PIXELFORMAT_RGBA4: out = SCE_GXM_TEXTURE_FORMAT_U4U4U4U4_RGBA; return true;
	case PIXELFORMAT_RGB565: out = SCE_GXM_TEXTURE_FORMAT_U5U6U5_RGB; return true;
	case PIXELFORMAT_DXT1: out = SCE_GXM_TEXTURE_FORMAT_UBC1_ABGR; return true;
	case PIXELFORMAT_DXT3: out = SCE_GXM_TEXTURE_FORMAT_UBC2_ABGR; return true;
	case PIXELFORMAT_DXT5: out = SCE_GXM_TEXTURE_FORMAT_UBC3_ABGR; return true;
	default: return false;
	}
}

Image::Image(const Slices &slices, const Settings &settings)
	: love::graphics::Image(slices, settings)
{
	create();
	for (int level = 0; level < (mipmapsType == MIPMAPS_DATA ? getMipmapCount() : 1); level++)
	{
		love::image::ImageDataBase *d = data.get(0, level);
		if (d)
			uploadImageData(d, level, 0, 0, 0);
	}
	if (mipmapsType == MIPMAPS_GENERATED)
		generateMipmaps();
	data.clear(); // the texture is all that is needed from now on
}

void Image::generateMipmaps()
{
	if (getMipmapCount() > 1 && !isCompressed() && vgxTextureGenerateMips(picture.texture) < 0)
		throw love::Exception("There can be no mipmaps of images with this pixel format here.");
}

Image::Image(TextureType textype, PixelFormat format, int width, int height, int slices, const Settings &settings)
	: love::graphics::Image(textype, format, width, height, slices, settings)
{
	create();
}

Image::~Image()
{
	device.drop(picture.texture);
}

void Image::create()
{
	SceGxmTextureFormat f;
	if (texType != TEXTURE_2D || !getFormat(format, f))
		throw love::Exception("Only plain 2D images are supported here.");
	validateDimensions(true);
	picture.texture = device.newTexture(pixelWidth, pixelHeight, f, isCompressed() ? VGX_TEX_SWIZZLED : VGX_TEX_LINEAR, getMipmapCount());
	applyState();
	int64 size = isCompressed() ? (int64) ((pixelWidth + 3) / 4) * ((pixelHeight + 3) / 4) * picture.texture->blockBytes
		: (int64) picture.texture->stride * pixelHeight;
	setGraphicsMemorySize(getMipmapCount() > 1 ? size * 4 / 3 : size);
}

void Image::applyState()
{
	apply(picture.texture, filter, wrap);
}

void Image::uploadByteData(PixelFormat, const void *data, size_t, int level, int, const Rect &r)
{
	bool whole = r.x == 0 && r.y == 0 && r.w == getPixelWidth(level) && r.h == getPixelHeight(level);
	if (getMipmapCount() > 1)
	{
		if (!whole)
			throw love::Exception("Images with mipmaps can only be replaced as a whole.");
		if (device.busy(picture.used))
			device.sync();
		vgxTextureUploadLevel(picture.texture, level, data, 0);
		return;
	}
	// The pictures with letters are the only ones in LA8. They only get new letters, where nothing was before that a draw could need.
	if (device.busy(picture.used) && format != PIXELFORMAT_LA8)
	{
		vgxTexture *old = picture.texture;
		vgxTexture *next = device.newTexture(pixelWidth, pixelHeight, old->format, old->layout);
		if (!whole)
			memcpy(next->data, old->data, (size_t) old->stride * pixelHeight);
		device.drop(old);
		picture.texture = next;
		picture.used = 0;
		applyState();
	}
	vgxTexture *t = picture.texture;
	if (isCompressed())
	{
		if (!whole)
			throw love::Exception("Compressed images can only be replaced as a whole.");
		vgxTextureUpload(t, data, 0);
		return;
	}
	const uint8 *from = (const uint8 *) data;
	uint8 *to = (uint8 *) t->data + r.y * t->stride + r.x * t->bytesPerTexel;
	size_t row = (size_t) r.w * t->bytesPerTexel;
	if (row == t->stride)
		memcpy(to, from, row * r.h);
	else
		for (int y = 0; y < r.h; y++, from += row, to += t->stride)
			memcpy(to, from, row);
}

void Image::setFilter(const Texture::Filter &f)
{
	if (!validateFilter(f, getMipmapsType() != MIPMAPS_NONE))
		throw love::Exception("Invalid texture filter.");
	Graphics::flushStreamDrawsGlobal();
	Texture::setFilter(f);
	applyState();
}

bool Image::setWrap(const Texture::Wrap &w)
{
	Graphics::flushStreamDrawsGlobal();
	wrap = w;
	if (wrap.s == WRAP_CLAMP_ZERO)
		wrap.s = WRAP_CLAMP;
	if (wrap.t == WRAP_CLAMP_ZERO)
		wrap.t = WRAP_CLAMP;
	applyState();
	return wrap.s == w.s && wrap.t == w.t;
}

// Canvas -----------------------------------------------------------------------------------------------------------------------------------------
Canvas::Canvas(const Settings &settings)
	: love::graphics::Canvas(settings)
{
	target.msaa = settings.msaa >= 4 ? 4 : settings.msaa >= 2 ? 2 : 0;
	initQuad();
	if (isPixelFormatDepthStencil(format))
		return;
	format = PIXELFORMAT_RGBA8;
	picture.texture = device.newTexture(pixelWidth, pixelHeight, SCE_GXM_TEXTURE_FORMAT_U8U8U8U8_ABGR, VGX_TEX_LINEAR); // empty
	target.texture = picture.texture;
	apply(picture.texture, filter, wrap);
	setGraphicsMemorySize((int64) picture.texture->stride * pixelHeight);
}

Canvas::~Canvas()
{
	device.drop(target);
}

void Canvas::setFilter(const Texture::Filter &f)
{
	if (!validateFilter(f, false))
		throw love::Exception("Invalid texture filter.");
	Graphics::flushStreamDrawsGlobal();
	Texture::setFilter(f);
	if (picture.texture)
		apply(picture.texture, filter, wrap);
}

bool Canvas::setWrap(const Texture::Wrap &w)
{
	Graphics::flushStreamDrawsGlobal();
	wrap = w;
	if (wrap.s == WRAP_CLAMP_ZERO)
		wrap.s = WRAP_CLAMP;
	if (wrap.t == WRAP_CLAMP_ZERO)
		wrap.t = WRAP_CLAMP;
	if (picture.texture)
		apply(picture.texture, filter, wrap);
	return wrap.s == w.s && wrap.t == w.t;
}

love::image::ImageData *Canvas::newImageData(love::image::Image *module, int slice, int mipmap, const Rect &r)
{
	love::image::ImageData *data = love::graphics::Canvas::newImageData(module, slice, mipmap, r);
	device.sync();
	const vgxTexture *t = picture.texture;
	uint8 *to = (uint8 *) data->getData();
	for (int y = 0; y < r.h; y++)
		memcpy(to + (size_t) y * r.w * 4, (const uint8 *) t->data + (size_t) (r.y + y) * t->stride + r.x * 4, (size_t) r.w * 4);
	return data;
}

} // vgx
} // graphics
} // love
