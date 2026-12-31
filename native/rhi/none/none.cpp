// A backend that draws nothing: what a picture costs the processor and the memory without a driver, also where there is no screen. Counts what
// the others count, and knows the uniforms from the text of a program.
#include "rhi/rhi.h"
#include <cstring>
#include <unordered_map>

namespace dgms::rhi {
namespace {

struct None final : Device {
	struct Tex {
		size_t bytes = 0;
	};
	Caps c;
	Stats s;
	std::unordered_map<uint32_t, size_t> textures, buffers;
	std::vector<std::vector<Uniform>> programs;
	std::vector<PipelineDesc> pipelines;
	uint32_t next = 0;
	size_t at_ = 0;

	None()
	{
		c.api = "none";
		c.version = "3.0";
		c.vendor = c.device = "none";
		c.program = "#version 300 es\n";
		c.es = c.flipped = true;
		c.maxTexture = 4096;
		c.maxSamples = 4;
		for (Format f : {Format::r8, Format::rg8, Format::rgba8, Format::rgb5a1, Format::rgb10a2, Format::rgba16f, Format::etc1, Format::etc2, Format::etc2a, Format::depth16, Format::depth24, Format::depth24s8})
			c.sampled[size_t(f)] = true;
		for (Format f : {Format::r8, Format::rg8, Format::rgba8, Format::rgb5a1, Format::rgb10a2, Format::depth16, Format::depth24, Format::depth24s8}) c.target[size_t(f)] = true;
	}
	const Caps &caps() const override { return c; }

	Texture texture(const TextureDesc &d) override
	{
		size_t n = 0;
		for (int i = 0, w = d.w, h = d.h; i < d.mips; i++, w = w > 1 ? w / 2 : 1, h = h > 1 ? h / 2 : 1) n += bytesOf(d.format, w, h);
		s.textures++;
		s.textureBytes += textures[++next] = n * size_t(d.samples);
		return {next};
	}
	void write(Texture, int, Rect, const void *, size_t) override {}
	void mipmaps(Texture) override {}
	void sampler(Texture, const Sampler &) override {}
	void read(Texture, Rect from, void *px) override { memset(px, 0, size_t(from.w) * size_t(from.h) * 4); }
	void drop(Texture t) override { s.textures--, s.textureBytes -= textures[t.n], textures.erase(t.n); }

	Buffer buffer(Kind, Usage, size_t bytes, const void *) override
	{
		s.buffers++;
		s.bufferBytes += buffers[++next] = bytes;
		return {next};
	}
	void write(Buffer, size_t, const void *, size_t) override {}
	void drop(Buffer b) override { s.buffers--, s.bufferBytes -= buffers[b.n], buffers.erase(b.n); }
	Buffer stream(Kind, const void *, size_t bytes, size_t align, size_t &at) override
	{
		at_ = (at_ + align - 1) / align * align;
		at = at_;
		at_ = (at_ + bytes) & 0xFFFFF;
		return {1u << 31};
	}

	static void find(std::string text, std::vector<Uniform> &all)
	{
		for (size_t p = 0; (p = text.find("extern ", p)) != std::string::npos;) text.replace(p, 7, "uniform "); // as LÖVE's shaders say it, too
		static const struct { const char *name; Uniform::Type t; } types[] = {{"float", Uniform::f}, {"vec2", Uniform::v2}, {"vec3", Uniform::v3}, {"vec4", Uniform::v4}, {"mat3", Uniform::m3}, {"mat4", Uniform::m4}, {"int", Uniform::i}, {"bool", Uniform::i}, {"sampler2D", Uniform::texture}, {"Image", Uniform::texture}};
		for (size_t p = 0; (p = text.find("uniform ", p)) != std::string::npos;) {
			p += 8;
			std::string line = text.substr(p, text.find(';', p) - p);
			for (auto &t : types) {
				size_t k = line.find(std::string(t.name) + " ");
				if (k == std::string::npos || (k && line[k - 1] != ' ')) continue;
				for (size_t a = k + strlen(t.name); a < line.size();) {
					size_t e = std::min(line.find(',', a), line.size());
					std::string n = line.substr(a, e - a);
					a = e + 1;
					n.erase(0, n.find_first_not_of(" \t\n"));
					Uniform u;
					u.type = t.t;
					if (size_t b = n.find('['); b != std::string::npos) u.count = std::max(1, atoi(n.c_str() + b + 1)), n.resize(b);
					n.resize(n.find_last_not_of(" \t\n") + 1);
					u.name = n;
					bool there = false;
					for (auto &o : all) there |= o.name == n;
					if (!there && !n.empty()) all.push_back(u);
				}
				break;
			}
		}
	}
	Program program(const std::string &v, const std::string &f, std::string &) override
	{
		std::vector<Uniform> all;
		find(v, all);
		find(f, all);
		int unit = 0;
		for (auto &u : all)
			if (u.type == Uniform::texture) u.unit = unit++;
		programs.push_back(all);
		return {uint32_t(programs.size())};
	}
	const std::vector<Uniform> &uniforms(Program p) override { return programs[p.n - 1]; }
	void drop(Program) override {}
	Pipeline pipeline(const PipelineDesc &d) override
	{
		for (size_t i = 0; i < pipelines.size(); i++)
			if (pipelines[i] == d) return {uint32_t(i + 1)};
		pipelines.push_back(d);
		return {uint32_t(pipelines.size())};
	}

	void begin(const Pass &) override { s.passes++; }
	void end() override {}
	void viewport(Rect) override {}
	void scissor(const Rect *) override {}
	void use(Pipeline) override {}
	void uniform(Program, int, const float *, int) override {}
	void bind(int, Texture) override {}
	void vertices(int, Buffer, size_t) override {}
	void indices(Buffer, size_t, bool) override {}
	void draw(int, int, int) override { s.draws++; }
	void drawIndexed(int, int, int) override { s.draws++; }
	void resized(int, int) override {}
	void present() override { s.draws = s.passes = 0; }
	Stats stats() const override { return s; }
};
} // namespace

std::unique_ptr<Device> openNone() { return std::make_unique<None>(); }

} // namespace dgms::rhi
