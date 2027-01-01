#include "graphics.h"
#include "trace.h"
#include "image/Image.h"
#include "image/ImageData.h"
#include "window/Window.h"
#include <algorithm>
#include <math.h>
#include <string.h>
#include <psp2/kernel/clib.h>

// For perf.txt: what happens here is counted as "vitaGL", see times.cpp
extern "C" int vita_timing;
extern "C" void vita_glBegin();
extern "C" void vita_glEnd();
struct Timed
{
	bool on = vita_timing;
	Timed() { if (on) vita_glBegin(); }
	~Timed() { if (on) vita_glEnd(); }
};

extern "C" int vgxi_GetLastFrame(const void **data, unsigned int *width, unsigned int *height, unsigned int *stride);

namespace love
{
namespace graphics
{
namespace vgx
{

Graphics::Graphics()
{
	setGammaCorrect(false);
	memset(&blend, 0, sizeof(blend));
	blend.colorMask = SCE_GXM_COLOR_MASK_ALL;
	auto window = getInstance<love::window::Window>(M_WINDOW);
	if (!window)
		return;
	window->setGraphics(this);
	if (!window->isOpen())
		return;
	int w, h;
	love::window::WindowSettings settings;
	window->getWindow(w, h, settings);
	double dpiW = w, dpiH = h;
	window->windowToDPICoords(&dpiW, &dpiH);
	setMode((int) dpiW, (int) dpiH, window->getPixelWidth(), window->getPixelHeight(), settings.stencil);
}

// What is made --------------------------------------------------------------------------------------------------------------------------------------
love::graphics::Image *Graphics::newImage(const Image::Slices &data, const Image::Settings &settings)
{
	return new Image(data, settings);
}

love::graphics::Image *Graphics::newImage(TextureType textype, PixelFormat format, int width, int height, int slices, const Image::Settings &settings)
{
	return new Image(textype, format, width, height, slices, settings);
}

love::graphics::Canvas *Graphics::newCanvas(const Canvas::Settings &settings)
{
	return new Canvas(settings);
}

love::graphics::Buffer *Graphics::newBuffer(size_t size, const void *data, BufferType type, vertex::Usage usage, uint32 mapflags)
{
	return new Buffer(size, data, type, usage, mapflags);
}

love::graphics::StreamBuffer *Graphics::newStreamBuffer(BufferType type, size_t size)
{
	return new StreamBuffer(type, size);
}

love::graphics::ShaderStage *Graphics::newShaderStageInternal(ShaderStage::StageType stage, const std::string &cachekey, const std::string &source, bool gles)
{
	bool standard = source == defaultShaderCode[Shader::STANDARD_DEFAULT][getShaderLanguageTarget()][0].source[stage];
	return new ShaderStage(this, stage, source, gles, cachekey, standard);
}

love::graphics::Shader *Graphics::newShaderInternal(love::graphics::ShaderStage *vertex, love::graphics::ShaderStage *pixel)
{
	return new Shader(vertex, pixel);
}

// The screen ----------------------------------------------------------------------------------------------------------------------------------------
void Graphics::setViewportSize(int width, int height, int pixelwidth, int pixelheight)
{
	this->width = width;
	this->height = height;
	this->pixelWidth = pixelwidth;
	this->pixelHeight = pixelheight;
	if (!isCanvasActive())
	{
		targetW = pixelwidth;
		targetH = pixelheight;
		projectionMatrix = Matrix4::ortho(0.0, (float) width, (float) height, 0.0, -10.0f, 10.0f);
		scissorDirty = true;
	}
}

bool Graphics::setMode(int width, int height, int pixelwidth, int pixelheight, bool)
{
	if (!device.start(SCE_GXM_MULTISAMPLE_NONE)) // the window did it before
		throw love::Exception("The graphics chip did not start.");
	created = true;
	initCapabilities();
	setViewportSize(width, height, pixelwidth, pixelheight);
	if (!streamBufferState.vb[0])
	{
		streamBufferState.vb[0] = newStreamBuffer(BUFFER_VERTEX, 1024 * 1024);
		streamBufferState.vb[1] = newStreamBuffer(BUFFER_VERTEX, 256 * 1024);
		streamBufferState.indexBuffer = newStreamBuffer(BUFFER_INDEX, sizeof(uint16) * LOVE_UINT16_MAX);
	}
	if (!Volatile::loadAll())
		::printf("Could not reload all volatile objects.\n");
	createQuadIndexBuffer();
	restoreState(states.back());

	// The one for videos and that for arrays of pictures are not there
	auto &standard = Shader::standardShaders[Shader::STANDARD_DEFAULT];
	if (!standard)
	{
		const auto &code = defaultShaderCode[Shader::STANDARD_DEFAULT][getShaderLanguageTarget()][0];
		standard = newShader(code.source[ShaderStage::STAGE_VERTEX], code.source[ShaderStage::STAGE_PIXEL]);
	}
	if (!Shader::current)
		standard->attach();
	return true;
}

void Graphics::unSetMode()
{
	if (!isCreated())
		return;
	flushStreamDraws();
	Volatile::unloadAll();
	for (auto &t : temporaryCanvases)
		t.canvas->release();
	temporaryCanvases.clear();
	created = false;
}

void Graphics::setActive(bool active)
{
	flushStreamDraws();
	this->active = active;
}

void Graphics::present(void *data)
{
	if (!isActive())
		return;
	if (isCanvasActive())
		throw love::Exception("present cannot be called while a Canvas is active.");
	deprecations.draw(this);
	flushStreamDraws();
	for (love::graphics::StreamBuffer *b : streamBufferState.vb)
		b->nextFrame();
	streamBufferState.indexBuffer->nextFrame();
	auto window = getInstance<love::window::Window>(M_WINDOW);
	if (window)
		window->swapBuffers(); // SDL calls vglSwapBuffers, see device.cpp
	drawCalls = canvasSwitchCount = drawCallsBatched = 0;
	Shader::switches = 0;
	if (!pendingScreenshotCallbacks.empty())
		takeScreenshots(data);
}

void Graphics::takeScreenshots(void *data)
{
	auto pending = pendingScreenshotCallbacks;
	pendingScreenshotCallbacks.clear();
	vgxFinish();
	const void *px = nullptr;
	unsigned int w = 0, h = 0, stride = 0;
	vgxi_GetLastFrame(&px, &w, &h, &stride);
	for (const auto &info : pending)
	{
		love::image::ImageData *img = nullptr;
		if (px)
		{
			img = getInstance<love::image::Image>(M_IMAGE)->newImageData(w, h, PIXELFORMAT_RGBA8);
			uint32_t *to = (uint32_t *) img->getData();
			for (unsigned int y = 0; y < h; y++)
				for (unsigned int x = 0; x < w; x++)
					*to++ = ((const uint32_t *) px)[y * stride + x] | 0xFF000000;
		}
		info.callback(&info, img, img ? data : nullptr);
		if (img)
			img->release();
	}
}

void Graphics::setCanvasInternal(const RenderTargets &rts, int w, int h, int pixelw, int pixelh, bool)
{
	flushStreamDraws();
	love::graphics::Canvas *canvas = rts.getFirstTarget().canvas;
	hasDepth = canvas && rts.depthStencil.canvas && rts.depthStencil.canvas->getPixelFormat() != PIXELFORMAT_STENCIL8;
	device.setTarget(canvas ? (Device::Target *) canvas->getRenderTargetHandle() : nullptr, hasDepth);
	applyDepth();
	targetW = pixelw;
	targetH = pixelh;
	projectionMatrix = Matrix4::ortho(0.0, (float) w, (float) h, 0.0, -10.0f, 10.0f); // the first row is the top one everywhere
	scissorDirty = true;
	if (states.back().scissor)
		setScissor(states.back().scissorRect);
}

// Drawing -------------------------------------------------------------------------------------------------------------------------------------------
void Graphics::applyScissor()
{
	scissorDirty = false;
	exact = false;
	cut = {0, 0, targetW, targetH};
	if (!states.back().scissor)
	{
		vgxSetScissor(0, 0, 0, 0, 0);
		return;
	}
	const Rect &r = states.back().scissorRect;
	double k = getCurrentDPIScale();
	int x0 = std::max(0, (int) (r.x * k)), y0 = std::max(0, (int) (r.y * k));
	int x1 = std::min(targetW, (int) (r.x * k) + (int) (r.w * k)), y1 = std::min(targetH, (int) (r.y * k) + (int) (r.h * k));
	cut = {x0, y0, std::max(0, x1 - x0), std::max(0, y1 - y0)};
	if (cut.w == 0 || cut.h == 0)
		return;
	vgxSetScissor(1, cut.x, cut.y, cut.w, cut.h); // rounded outward to tiles
	exact = x0 % 32 || y0 % 32 || (x1 % 32 && x1 < targetW) || (y1 % 32 && y1 < targetH);
	const int at[] = {x0, y0, x1, y1};
	std::copy(at, at + 4, edges);
}

bool Graphics::prepare(const Shader::Input &in, Texture *texture, CullMode cull)
{
	if (!Shader::current)
		return false;
	if (device.open())
		scissorDirty = true; // a new scene begins without
	if (scissorDirty)
		applyScissor();
	if (cut.w == 0 || cut.h == 0)
		return false;
	bool turned = states.back().winding == vertex::WINDING_CW;
	vgxSetCullMode(cull == CULL_NONE ? VGX_CULL_NONE : (cull == CULL_BACK) != turned ? VGX_CULL_BACK : VGX_CULL_FRONT);
	Matrix4 m(projectionMatrix, getTransform());
	const Colorf &c = states.back().color;
	float color[] = {c.r, c.g, c.b, c.a};
	const Shader::Matrices matrices = {m.getElements(), getTransform().getElements(), projectionMatrix.getElements()};
	((Shader *) Shader::current)->prepare(in, matrices, color, edges, exact, texture, targetW, targetH);
	return true;
}

void Graphics::drawn(int error, const Shader::Input &in, SceGxmPrimitiveType primitive, int count, bool index, Texture *texture)
{
	drawCalls++;
	const vgxTexture *t = texture ? ((Picture *) texture->getHandle())->texture : nullptr;
	const auto &b = in.buffers->info[in.attributes->attribs[ATTRIB_POS].bufferIndex];
	trace.draw(Shader::current, exact, primitive, count, index, (const uint8 *) b.buffer->getHandle() + b.offset, t ? t->data : nullptr,
		t ? t->width : 0, t ? t->height : 0, t ? (uint32_t) t->format : 0, error);
}

static SceGxmPrimitiveType getPrimitive(PrimitiveType t)
{
	return t == PRIMITIVE_TRIANGLE_STRIP ? SCE_GXM_PRIMITIVE_TRIANGLE_STRIP : t == PRIMITIVE_TRIANGLE_FAN ? SCE_GXM_PRIMITIVE_TRIANGLE_FAN
		: t == PRIMITIVE_POINTS ? SCE_GXM_PRIMITIVE_POINTS : SCE_GXM_PRIMITIVE_TRIANGLES;
}

void Graphics::draw(const DrawCommand &cmd)
{
	Timed timed;
	Shader::Input in(cmd.attributes, cmd.buffers);
	const int MOST = cmd.primitiveType == PRIMITIVE_TRIANGLES ? 65535 : 65536; // whole triangles
	if (cmd.vertexCount > MOST && cmd.primitiveType != PRIMITIVE_TRIANGLES && cmd.primitiveType != PRIMITIVE_POINTS)
		throw love::Exception("At most 65536 vertices without a vertex map can be drawn at once.");
	for (int start = 0; start < cmd.vertexCount; start += MOST)
	{
		int count = std::min(cmd.vertexCount - start, MOST);
		in.skip = cmd.vertexStart + start;
		SceGxmPrimitiveType p = getPrimitive(cmd.primitiveType);
		if (prepare(in, cmd.texture, cmd.cullMode))
			drawn(vgxDrawArrays(p, 0, count), in, p, count, false, cmd.texture);
	}
}

void Graphics::draw(const DrawIndexedCommand &cmd)
{
	Timed timed;
	Shader::Input in(cmd.attributes, cmd.buffers);
	in.index32 = cmd.indexType == INDEX_UINT32;
	if (prepare(in, cmd.texture, cmd.cullMode))
	{
		SceGxmPrimitiveType p = getPrimitive(cmd.primitiveType);
		drawn(vgxDrawElements(p, in.index32 ? SCE_GXM_INDEX_FORMAT_U32 : SCE_GXM_INDEX_FORMAT_U16,
			(const uint8 *) cmd.indexBuffer->getHandle() + cmd.indexBufferOffset, cmd.indexCount), in, p, cmd.indexCount, true, cmd.texture);
	}
}

void Graphics::drawQuads(int start, int count, const vertex::Attributes &attributes, const vertex::BufferBindings &buffers, Texture *texture)
{
	Timed timed;
	const int MOST = LOVE_UINT16_MAX / 4;
	Shader::Input in(&attributes, &buffers);
	for (; count > 0; start += MOST, count -= MOST)
	{
		in.skip = start * 4;
		if (prepare(in, texture))
			drawn(vgxDrawElements(SCE_GXM_PRIMITIVE_TRIANGLES, SCE_GXM_INDEX_FORMAT_U16, (const void *) quadIndexBuffer->getHandle(), std::min(count, MOST) * 6), in,
				SCE_GXM_PRIMITIVE_TRIANGLES, std::min(count, MOST) * 6, true, texture);
	}
}

void Graphics::clear(OptionalColorf c, OptionalInt, OptionalDouble depth)
{
	depth.hasValue = depth.hasValue && hasDepth;
	if (!c.hasValue && !depth.hasValue)
		return;
	flushStreamDraws();
	Timed timed;
	const Colorf &v = c.value;
	float z = depth.hasValue ? std::min(std::max((float) depth.value, 0.0f), 1.0f) : 1.0f;
	float rgba[] = {v.r, v.g, v.b, v.a};
	uint32_t whole = 0;
	for (float &f : rgba)
	{
		f = std::min(std::max(f, 0.0f), 1.0f);
		whole = whole << 8 | (uint32_t) (f * 255.0f + 0.5f);
	}
	if (!device.isOpen() && !states.back().scissor)
	{
		device.open(c.hasValue, whole, depth.hasValue, z);
		scissorDirty = true;
		return;
	}

	// In the middle of a scene, or only a part: a rectangle over everything
	if (device.open())
		scissorDirty = true;
	if (scissorDirty)
		applyScissor();
	if (cut.w == 0 || cut.h == 0)
		return;
	static vertex::Attributes attributes;
	static vertex::BufferBindings buffers;
	if (!attributes.isEnabled(ATTRIB_POS))
	{
		const float corners[] = {-1, 1, 1, 1, -1, -1, 1, -1};
		attributes.set(ATTRIB_POS, vertex::DATA_FLOAT, 2, 0, 0);
		attributes.setBufferLayout(0, sizeof(float) * 2);
		buffers.set(0, new Buffer(sizeof(corners), corners, BUFFER_VERTEX, vertex::USAGE_STATIC, 0), 0);
	}
	Shader::Input in(&attributes, &buffers);
	Matrix4 none;
	float m[16];
	std::copy(none.getElements(), none.getElements() + 16, m);
	m[14] = z * 2.0f - 1.0f;
	const Shader::Matrices matrices = {m, none.getElements(), none.getElements()};
	((Shader *) Shader::standardShaders[Shader::STANDARD_DEFAULT])->prepare(in, matrices, rgba, edges, exact, nullptr, targetW, targetH);
	vgxSetCullMode(VGX_CULL_NONE);
	vgxSetDepthTest(depth.hasValue, SCE_GXM_DEPTH_FUNC_ALWAYS);
	vgxSetDepthWrite(depth.hasValue);
	SceGxmBlendInfo over = blend;
	if (!c.hasValue)
		over.colorMask = SCE_GXM_COLOR_MASK_NONE;
	over.colorFunc = over.alphaFunc = SCE_GXM_BLEND_FUNC_ADD;
	over.colorSrc = over.alphaSrc = SCE_GXM_BLEND_FACTOR_ONE;
	over.colorDst = over.alphaDst = SCE_GXM_BLEND_FACTOR_ZERO;
	vgxSetBlendInfo(over.colorMask == SCE_GXM_COLOR_MASK_ALL ? nullptr : &over);
	vgxDrawArrays(SCE_GXM_PRIMITIVE_TRIANGLE_STRIP, 0, 4);
	applyBlend();
	applyDepth();
}

void Graphics::clear(const std::vector<OptionalColorf> &colors, OptionalInt stencil, OptionalDouble depth)
{
	if (!colors.empty())
		clear(colors[0], stencil, depth);
}

// State ---------------------------------------------------------------------------------------------------------------------------------------------
void Graphics::setColor(Colorf c)
{
	c.r = std::min(std::max(c.r, 0.0f), 1.0f);
	c.g = std::min(std::max(c.g, 0.0f), 1.0f);
	c.b = std::min(std::max(c.b, 0.0f), 1.0f);
	c.a = std::min(std::max(c.a, 0.0f), 1.0f);
	states.back().color = c; // LÖVE puts it into the vertices of what it collects
}

void Graphics::setScissor(const Rect &rect)
{
	flushStreamDraws();
	states.back().scissor = true;
	states.back().scissorRect = rect;
	scissorDirty = true;
}

void Graphics::setScissor()
{
	if (states.back().scissor)
		flushStreamDraws();
	states.back().scissor = false;
	scissorDirty = true;
}

void Graphics::drawToStencilBuffer(StencilAction, int)
{
	throw love::Exception("There is no stencil here.");
}

void Graphics::setStencilTest(CompareMode compare, int value)
{
	if (compare != COMPARE_ALWAYS)
		throw love::Exception("There is no stencil here.");
	states.back().stencilCompare = compare;
	states.back().stencilTestValue = value;
}

void Graphics::setDepthMode(CompareMode compare, bool write)
{
	if (states.back().depthTest != compare || states.back().depthWrite != write)
		flushStreamDraws();
	states.back().depthTest = compare;
	states.back().depthWrite = write;
	applyDepth();
}

void Graphics::applyDepth()
{
	static const SceGxmDepthFunc FUNCTIONS[] = {SCE_GXM_DEPTH_FUNC_LESS, SCE_GXM_DEPTH_FUNC_LESS_EQUAL, SCE_GXM_DEPTH_FUNC_EQUAL,
		SCE_GXM_DEPTH_FUNC_GREATER_EQUAL, SCE_GXM_DEPTH_FUNC_GREATER, SCE_GXM_DEPTH_FUNC_NOT_EQUAL, SCE_GXM_DEPTH_FUNC_ALWAYS, SCE_GXM_DEPTH_FUNC_NEVER};
	const DisplayState &s = states.back();
	vgxSetDepthTest(hasDepth && (s.depthTest != COMPARE_ALWAYS || s.depthWrite), FUNCTIONS[s.depthTest]);
	vgxSetDepthWrite(hasDepth && s.depthWrite);
}

void Graphics::setFrontFaceWinding(vertex::Winding winding)
{
	if (states.back().winding != winding)
		flushStreamDraws();
	states.back().winding = winding;
}

void Graphics::setColorMask(ColorMask mask)
{
	flushStreamDraws();
	blend.colorMask = (mask.r ? SCE_GXM_COLOR_MASK_R : 0) | (mask.g ? SCE_GXM_COLOR_MASK_G : 0) | (mask.b ? SCE_GXM_COLOR_MASK_B : 0)
		| (mask.a ? SCE_GXM_COLOR_MASK_A : 0);
	applyBlend();
	states.back().colorMask = mask;
}

void Graphics::applyBlend()
{
	bool replaces = blend.colorFunc == SCE_GXM_BLEND_FUNC_ADD && blend.colorSrc == SCE_GXM_BLEND_FACTOR_ONE && blend.colorDst == SCE_GXM_BLEND_FACTOR_ZERO
		&& blend.alphaSrc == SCE_GXM_BLEND_FACTOR_ONE && blend.alphaDst == SCE_GXM_BLEND_FACTOR_ZERO;
	vgxSetBlendInfo(replaces && blend.colorMask == SCE_GXM_COLOR_MASK_ALL ? nullptr : &blend);
}

void Graphics::setBlendMode(BlendMode mode, BlendAlpha alphamode)
{
	if (mode != states.back().blendMode || alphamode != states.back().blendAlphaMode)
		flushStreamDraws();
	if (alphamode != BLENDALPHA_PREMULTIPLIED && (mode == BLEND_LIGHTEN || mode == BLEND_DARKEN || mode == BLEND_MULTIPLY))
	{
		const char *name = "unknown";
		getConstant(mode, name);
		throw love::Exception("The '%s' blend mode must be used with premultiplied alpha.", name);
	}
	SceGxmBlendFunc func = SCE_GXM_BLEND_FUNC_ADD;
	SceGxmBlendFactor src = SCE_GXM_BLEND_FACTOR_ONE, srcA = SCE_GXM_BLEND_FACTOR_ONE, dst = SCE_GXM_BLEND_FACTOR_ZERO;
	switch (mode)
	{
	case BLEND_ALPHA:
		dst = SCE_GXM_BLEND_FACTOR_ONE_MINUS_SRC_ALPHA;
		break;
	case BLEND_MULTIPLY:
		src = srcA = SCE_GXM_BLEND_FACTOR_DST_COLOR;
		break;
	case BLEND_SUBTRACT:
	case BLEND_ADD:
		if (mode == BLEND_SUBTRACT)
			func = SCE_GXM_BLEND_FUNC_REVERSE_SUBTRACT;
		srcA = SCE_GXM_BLEND_FACTOR_ZERO;
		dst = SCE_GXM_BLEND_FACTOR_ONE;
		break;
	case BLEND_LIGHTEN:
		func = SCE_GXM_BLEND_FUNC_MAX;
		break;
	case BLEND_DARKEN:
		func = SCE_GXM_BLEND_FUNC_MIN;
		break;
	case BLEND_SCREEN:
		dst = SCE_GXM_BLEND_FACTOR_ONE_MINUS_SRC_COLOR;
		break;
	default:
		break;
	}
	if (src == SCE_GXM_BLEND_FACTOR_ONE && alphamode == BLENDALPHA_MULTIPLY && mode != BLEND_NONE)
		src = SCE_GXM_BLEND_FACTOR_SRC_ALPHA;
	blend.colorFunc = blend.alphaFunc = func;
	blend.colorSrc = src;
	blend.alphaSrc = srcA;
	blend.colorDst = blend.alphaDst = dst;
	applyBlend();
	states.back().blendMode = mode;
	states.back().blendAlphaMode = alphamode;
}

// What there is -------------------------------------------------------------------------------------------------------------------------------------
bool Graphics::isCanvasFormatSupported(PixelFormat format, bool readable) const
{
	if (isPixelFormatDepthStencil(format))
		return !readable;
	return readable && (format == PIXELFORMAT_NORMAL || format == PIXELFORMAT_RGBA8);
}

bool Graphics::isImageFormatSupported(PixelFormat format, bool) const
{
	SceGxmTextureFormat f;
	return Image::getFormat(format, f);
}

Graphics::RendererInfo Graphics::getRendererInfo() const
{
	RendererInfo info;
	info.name = "VitaGX";
	info.version = std::to_string(VGX_VERSION_MAJOR) + "." + std::to_string(VGX_VERSION_MINOR) + "." + std::to_string(VGX_VERSION_PATCH);
	info.vendor = "Imagination Technologies";
	info.device = "SGX543MP4+";
	return info;
}

void Graphics::initCapabilities()
{
	for (bool &f : capabilities.features)
		f = false;
	capabilities.features[FEATURE_LIGHTEN] = true;
	capabilities.features[FEATURE_FULL_NPOT] = true;
	capabilities.features[FEATURE_PIXEL_SHADER_HIGHP] = true;
	for (double &l : capabilities.limits)
		l = 1;
	capabilities.limits[LIMIT_TEXTURE_SIZE] = 4096;
	capabilities.limits[LIMIT_CANVAS_MSAA] = 4;
	for (int i = 0; i < TEXTURE_MAX_ENUM; i++)
		capabilities.textureTypes[i] = i == TEXTURE_2D;
}

} // vgx
} // graphics
} // love
