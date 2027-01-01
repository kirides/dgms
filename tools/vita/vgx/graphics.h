// love.graphics on VitaGX, without OpenGL: what this engine draws with, and no more. Not there: the stencil, textures in vertex shaders, canvases
// with mipmaps or other formats than RGBA8, several canvases at once, other pictures than plain 2D ones, wireframes, the size of points.
#pragma once
#include "resources.h"
#include "shader.h"
#include "graphics/Graphics.h"

namespace love
{
namespace graphics
{
namespace vgx
{

class Graphics final : public love::graphics::Graphics
{
public:
	Graphics();
	virtual ~Graphics() {}
	const char *getName() const override { return "love.graphics.vgx"; }

	love::graphics::Image *newImage(const Image::Slices &data, const Image::Settings &settings) override;
	love::graphics::Image *newImage(TextureType textype, PixelFormat format, int width, int height, int slices, const Image::Settings &settings) override;
	love::graphics::Canvas *newCanvas(const Canvas::Settings &settings) override;
	love::graphics::Buffer *newBuffer(size_t size, const void *data, BufferType type, vertex::Usage usage, uint32 mapflags) override;

	void setViewportSize(int width, int height, int pixelwidth, int pixelheight) override;
	bool setMode(int width, int height, int pixelwidth, int pixelheight, bool windowhasstencil) override;
	void unSetMode() override;
	void setActive(bool active) override;

	void draw(const DrawCommand &cmd) override;
	void draw(const DrawIndexedCommand &cmd) override;
	void drawQuads(int start, int count, const vertex::Attributes &attributes, const vertex::BufferBindings &buffers, Texture *texture) override;

	void clear(OptionalColorf color, OptionalInt stencil, OptionalDouble depth) override;
	void clear(const std::vector<OptionalColorf> &colors, OptionalInt stencil, OptionalDouble depth) override;
	void discard(const std::vector<bool> &, bool) override {}
	void present(void *screenshotCallbackData) override;

	void setColor(Colorf c) override;
	void setScissor(const Rect &rect) override;
	void setScissor() override;
	void drawToStencilBuffer(StencilAction action, int value) override;
	void stopDrawToStencilBuffer() override {}
	void setStencilTest(CompareMode compare, int value) override;
	void setDepthMode(CompareMode compare, bool write) override;
	void setFrontFaceWinding(vertex::Winding winding) override;
	void setColorMask(ColorMask mask) override;
	void setBlendMode(BlendMode mode, BlendAlpha alphamode) override;
	void setPointSize(float size) override { states.back().pointSize = size; }
	void setWireframe(bool enable) override { states.back().wireframe = enable; }

	bool isCanvasFormatSupported(PixelFormat format) const override { return isCanvasFormatSupported(format, true); }
	bool isCanvasFormatSupported(PixelFormat format, bool readable) const override;
	bool isImageFormatSupported(PixelFormat format, bool sRGB) const override;
	Renderer getRenderer() const override { return RENDERER_OPENGLES; } // for the kind of shaders it takes
	RendererInfo getRendererInfo() const override;
	Shader::Language getShaderLanguageTarget() const override { return Shader::LANGUAGE_ESSL1; }

private:
	love::graphics::ShaderStage *newShaderStageInternal(ShaderStage::StageType stage, const std::string &cachekey, const std::string &source, bool gles) override;
	love::graphics::Shader *newShaderInternal(love::graphics::ShaderStage *vertex, love::graphics::ShaderStage *pixel) override;
	love::graphics::StreamBuffer *newStreamBuffer(BufferType type, size_t size) override;
	void setCanvasInternal(const RenderTargets &rts, int w, int h, int pixelw, int pixelh, bool hasSRGBcanvas) override;
	void initCapabilities() override;
	void getAPIStats(int &shaderswitches) const override { shaderswitches = Shader::switches; }

	bool prepare(const Shader::Input &in, Texture *texture, CullMode cull = CULL_NONE); // false if nothing would be seen
	void drawn(int error, const Shader::Input &in, SceGxmPrimitiveType primitive, int count, bool index, Texture *texture);
	void applyScissor();
	void applyBlend();
	void applyDepth();
	void takeScreenshots(void *data);

	int targetW = 0, targetH = 0; // px
	SceGxmBlendInfo blend;
	Rect cut = {0, 0, 0, 0};  // the scissor in px, inside the target
	float edges[4];           // the same as left, top, right, bottom
	bool exact = false;       // the chip can't cut there by itself
	bool scissorDirty = true;
	bool hasDepth = false;    // the target
};

} // vgx
} // graphics
} // love
