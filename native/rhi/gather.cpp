// A device that hands all draws of a pass to another one at once. What is drawn once (stream()) gathers in memory meanwhile and goes over in
// one piece: each piece costs a call that maps a buffer, and drivers of phones take long for those. Anything that changes a texture, a buffer
// or a program first sends off what was drawn before it.
#include "rhi/rhi.h"
#include <cstring>

namespace dgms::rhi {
namespace {

struct Gathered final : Device {
	enum What : uint8_t { VIEWPORT, SCISSOR, NOSCISSOR, USE, UNIFORM, BIND, VERTICES, INDICES, DRAW, INDEXED };
	struct Command {
		What what;
		bool wide = false, own = false; // own: it lies in `mine`
		int a = 0, b = 0, c = 0, d = 0;
		size_t at = 0;
	};
	static constexpr size_t MOST = 768 << 10; // bytes: then it is sent off, within a pass as well
	static constexpr uint32_t MINE = 0xFFFFFFF0u; // + the kind: a buffer that is not there yet

	std::unique_ptr<Device> to;
	std::vector<Command> commands;
	std::vector<float> numbers;
	std::vector<uint8_t> mine[2];
	uint32_t draws = 0;
	explicit Gathered(std::unique_ptr<Device> d) : to(std::move(d)) {}

	void add(const Command &c) { commands.push_back(c); }
	void send()
	{
		if (commands.empty()) return;
		Buffer b[2];
		size_t from[2] = {0, 0};
		for (int k = 0; k < 2; k++)
			if (!mine[k].empty()) b[k] = to->stream(Kind(k), mine[k].data(), mine[k].size(), 16, from[k]);
		for (const Command &c : commands) {
			switch (c.what) {
			case VIEWPORT: to->viewport({c.a, c.b, c.c, c.d}); break;
			case SCISSOR: {
				Rect r{c.a, c.b, c.c, c.d};
				to->scissor(&r);
				break;
			}
			case NOSCISSOR: to->scissor(nullptr); break;
			case USE: to->use({uint32_t(c.a)}); break;
			case UNIFORM: to->uniform({uint32_t(c.a)}, c.b, numbers.data() + c.at, c.c); break;
			case BIND: to->bind(c.a, {uint32_t(c.b)}); break;
			case VERTICES: to->vertices(c.a, c.own ? b[0] : Buffer{uint32_t(c.b)}, c.own ? from[0] + c.at : c.at); break;
			case INDICES: to->indices(c.own ? b[1] : Buffer{uint32_t(c.b)}, c.own ? from[1] + c.at : c.at, c.wide); break;
			case DRAW: to->draw(c.a, c.b, c.c); break;
			case INDEXED: to->drawIndexed(c.a, c.b, c.c); break;
			}
		}
		commands.clear();
		numbers.clear();
		for (auto &m : mine) m.clear();
		draws = 0;
	}

	const Caps &caps() const override { return to->caps(); }
	Texture texture(const TextureDesc &d) override { return to->texture(d); }
	void write(Texture t, int mip, Rect r, const void *px, size_t bytes) override { send(), to->write(t, mip, r, px, bytes); }
	void mipmaps(Texture t) override { send(), to->mipmaps(t); }
	void sampler(Texture t, const Sampler &s) override { send(), to->sampler(t, s); }
	void read(Texture t, Rect r, void *out) override { send(), to->read(t, r, out); }
	void drop(Texture t) override
	{
		if (t) send(), to->drop(t);
	}
	Buffer buffer(Kind k, Usage u, size_t bytes, const void *data) override { return to->buffer(k, u, bytes, data); }
	void write(Buffer b, size_t at, const void *data, size_t bytes) override { send(), to->write(b, at, data, bytes); }
	void drop(Buffer b) override
	{
		if (b) send(), to->drop(b);
	}
	Buffer stream(Kind kind, const void *data, size_t bytes, size_t align, size_t &at) override
	{
		auto &m = mine[size_t(kind)];
		at = (m.size() + align - 1) / align * align;
		m.resize(at + bytes);
		memcpy(m.data() + at, data, bytes);
		return {MINE + uint32_t(kind)};
	}
	Program program(const std::string &v, const std::string &f, std::string &error) override { return to->program(v, f, error); }
	const std::vector<Uniform> &uniforms(Program p) override { return to->uniforms(p); }
	void drop(Program p) override
	{
		if (p) send(), to->drop(p);
	}
	Pipeline pipeline(const PipelineDesc &d) override { return to->pipeline(d); }

	void begin(const Pass &p) override { send(), to->begin(p); }
	void end() override { send(), to->end(); }
	void viewport(Rect r) override { add({.what = VIEWPORT, .a = r.x, .b = r.y, .c = r.w, .d = r.h}); }
	void scissor(const Rect *r) override { r ? add({.what = SCISSOR, .a = r->x, .b = r->y, .c = r->w, .d = r->h}) : add({.what = NOSCISSOR}); }
	void use(Pipeline p) override
	{
		if (mine[0].size() + mine[1].size() > MOST) send(); // here, as all that a draw needs comes after it
		add({.what = USE, .a = int(p.n)});
	}
	void uniform(Program p, int which, const float *v, int count) override
	{
		add({.what = UNIFORM, .a = int(p.n), .b = which, .c = count, .at = numbers.size()});
		numbers.insert(numbers.end(), v, v + size_t(count) * size_t(to->uniforms(p)[size_t(which)].floats()));
	}
	void bind(int unit, Texture t) override { add({.what = BIND, .a = unit, .b = int(t.n)}); }
	void vertices(int slot, Buffer b, size_t at) override { add({.what = VERTICES, .own = b.n == MINE, .a = slot, .b = int(b.n), .at = at}); }
	void indices(Buffer b, size_t at, bool wide) override { add({.what = INDICES, .wide = wide, .own = b.n == MINE + 1, .b = int(b.n), .at = at}); }
	void draw(int first, int count, int times) override { draws++, add({.what = DRAW, .a = first, .b = count, .c = times}); }
	void drawIndexed(int first, int count, int times) override { draws++, add({.what = INDEXED, .a = first, .b = count, .c = times}); }

	void resized(int w, int h) override { send(), to->resized(w, h); }
	void present() override { send(), to->present(); }
	Stats stats() const override
	{
		Stats s = to->stats();
		s.draws += draws;
		return s;
	}
};
} // namespace

std::unique_ptr<Device> gather(std::unique_ptr<Device> d) { return d ? std::make_unique<Gathered>(std::move(d)) : nullptr; }

} // namespace dgms::rhi
