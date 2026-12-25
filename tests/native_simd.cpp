// The C++ of the game (tools/vita/convert.cpp and synth.cpp) on made-up pictures and a made-up tune: prints a checksum of what each function
// returns, which has to be the same with SSE2, NEON and without either. With "time" as argument it prints milliseconds instead.
// tests/native_simd.sh builds and compares it for several processors.
#include <math.h>
#include <stdio.h>
#include <string.h>
#include <algorithm>
#include <chrono>
#include <functional>
#include <initializer_list>
#include <string>
#include "convert.h"
#include "synth.h"
#include "simd.h"

using namespace convert;

namespace
{

// Each number in an order that C++ fixes, so in { } but not as arguments or with +: compilers differ there
uint32_t state = 4711;
int dice(int a, int b)
{
	state = state * 1664525u + 1013904223u;
	return a + (int) ((state >> 8) % (uint32_t) (b - a + 1));
}
std::string junk(size_t n) // runs of the same byte, many of them 0, as in pictures
{
	std::string s;
	while (s.size() < n)
	{
		const size_t many = dice(1, 12);
		s.append(std::min(many, n - s.size()), (char) (dice(0, 1) ? dice(0, 255) : 0));
	}
	return s;
}
std::string random(size_t n)
{
	std::string s(n, '\0');
	for (char &c : s)
		c = (char) dice(0, 255);
	return s;
}
std::string join(std::initializer_list<std::string> parts)
{
	std::string s;
	for (const std::string &part : parts)
		s += part;
	return s;
}
const uint8_t *at(const std::string &s) { return (const uint8_t *) s.data(); }
Bytes bytes(const std::string &s)
{
	Bytes b;
	b.data = at(s), b.size = s.size();
	return b;
}

bool timing;
struct Sum
{
	const char *name;
	uint64_t hash = 1469598103934665603u;
	size_t count = 0;
	explicit Sum(const char *n) : name(n) {}
	void add(const void *p, size_t n)
	{
		for (size_t i = 0; i < n; i++)
			hash = (hash ^ ((const uint8_t *) p)[i]) * 1099511628211u;
		count += n;
	}
	void add(const std::string &s) { add(s.data(), s.size()); }
	~Sum()
	{
		if (!timing)
			printf("%-9s %08x%08x of %u bytes\n", name, (unsigned) (hash >> 32), (unsigned) hash, (unsigned) count);
	}
};

// Colours of a picture: 0 noise, 1 a soft gradient, 2 greys, 3 few colours, 4 two colours
std::string picture(int w, int h, int kind)
{
	std::string s(4 * (size_t) w * h, '\0');
	const int a = dice(1, 9), b = dice(1, 9), from = dice(0, 90);
	uint8_t few[4][3];
	for (auto &c : few)
		for (uint8_t &v : c)
			v = (uint8_t) dice(0, 255);
	for (int y = 0; y < h; y++)
		for (int x = 0; x < w; x++)
		{
			uint8_t *p = (uint8_t *) &s[4 * ((size_t) y * w + x)];
			const int k = dice(0, kind == 4 ? 1 : 3);
			for (int i = 0; i < 3; i++)
				p[i] = (uint8_t) (kind == 0 ? dice(0, 255) : kind == 1 ? from + x / a + y / (b + i) + dice(0, 2) : kind == 2 ? from + (x + y) / a : few[k][i]);
			p[3] = (uint8_t) (dice(0, 2) ? dice(0, 255) : 0);
		}
	return s;
}

void pictures()
{
	std::atomic<bool> stop{false};
	std::string out;
	{
		Sum sum("bc1");
		for (int i = 0; i < 400; i++)
		{
			const int w = dice(1, 90), h = dice(1, 90);
			bc1(at(picture(w, h, i % 5)), w, h, out, stop);
			sum.add(out);
		}
	}
	{
		Sum sum("shorten");
		for (int i = 0; i < 200; i++)
		{
			const int n = dice(1, 300);
			const std::string px = random(4 * n);
			std::string to(2 * n, '\0');
			shorten(at(px), (uint16_t *) (void *) &to[0], n);
			sum.add(to);
		}
	}
	{
		Sum sum("holes");
		for (int i = 0; i < 400; i++)
		{
			const int n = dice(0, 5000), skip = dice(0, 15);
			const std::string a = junk(n + skip), b = junk(n + skip);
			const uint32_t counts[2] = {(uint32_t) holes(at(a) + skip, nullptr, n), (uint32_t) holes(at(a) + skip, at(b) + skip, n)};
			sum.add(counts, sizeof(counts));
		}
	}
	{
		Sum sum("columns"), cut("trim");
		for (int i = 0; i < 300; i++)
		{
			const int w = dice(1, 70), h = dice(1, 50), x1 = dice(0, w), x2 = dice(x1, w), y1 = dice(0, h), y2 = dice(y1, h);
			std::string px = random(4 * w * h);
			for (int y = 0; y < h; y++)
				for (int x = 0; x < w; x++)
					if (x < x1 || x >= x2 || y < y1 || y >= y2 || dice(0, 3))
						px[4 * (y * w + x) + 3] = 0;
			int top, box[4] = {};
			std::vector<int> first, last;
			columns(at(px), w, h, top, first, last);
			sum.add(&top, sizeof(top));
			sum.add(first.data(), w * sizeof(int));
			sum.add(last.data(), w * sizeof(int));
			trim(px, w, h, box);
			cut.add(box, sizeof(box));
			cut.add(px);
		}
	}
	{
		Sum sum("cells"), layers("water"), colours("paint"), sprites("objects");
		for (int i = 0; i < 60; i++)
		{
			const std::string tiles = junk(32 * dice(1, 700) + dice(0, 31)), palette = random(1024);
			Cells c;
			c.w = dice(1, 20), c.h = dice(1, 20), c.from = dice(0, 40), c.four = i % 3 != 0;
			c.tiles = bytes(tiles);
			c.colours = i % 2 ? at(palette) : nullptr;
			for (size_t k = 0; k < c.w * c.h; k++)
				c.entries.push_back(dice(0, 65535));
			uint8_t seen[256];
			cells(c, out, seen);
			sum.add(out);
			sum.add(seen, 256);

			const int w = 8 * (int) c.w, h = 8 * (int) c.h;
			std::string a = junk(w * h), b = junk(w * h), makes;
			for (int k = 0; k < 256; k++)
				makes += (char) (dice(0, 2) * (k || i % 4));
			water({{at(a), at(makes), (size_t) w, (size_t) h}, {at(b), at(makes), (size_t) h, (size_t) w}}, w, h, i % 2, out);
			layers.add(out);
			paint(bytes(a), at(palette), out);
			colours.add(out);

			std::vector<Object> list;
			for (int k = 0; k < 9; k++)
			{
				const int size = 8 << dice(0, 3);
				list.push_back({dice(0, 200), dice(0, 200), size, 8 << dice(0, 3), dice(-500, (int) tiles.size()), 16 * dice(0, 17), dice(0, 1) == 1, dice(0, 1) == 1});
			}
			objects(list, c.tiles, c.four, bytes(palette.substr(0, i % 5 ? 1024 : 100)), 264, 264, out);
			sprites.add(out);
		}
	}
}

// Packed at random, so that parts are copied from everywhere: near, overlapping, and from before the beginning
std::string packed(int kind, int n)
{
	std::string s{(char) kind, (char) n, (char) (n >> 8), (char) (n >> 16)};
	for (int o = 0; o < n;)
	{
		const int flags = dice(0, 255);
		s += (char) flags;
		for (int k = 0; k < 8; k++)
			if ((kind ? flags << k & 128 : !(flags >> k & 1)) != 0)
			{
				const int back = dice(0, dice(0, 1) ? 20 : 4095), many = dice(kind == 0x11 ? 2 : 0, 15);
				if (kind)
					s += (char) (many << 4 | back >> 8), s += (char) back;
				else
					s += (char) back, s += (char) (back >> 8 << 4 | many);
				o += many + 1;
			}
			else
				s += (char) dice(0, 255), o++;
	}
	return s;
}
void files()
{
	Sum sum("unpack");
	for (int i = 0; i < 300; i++)
		for (int kind : {0, 0x10, 0x11})
		{
			const int n = dice(1, 9000);
			const std::string s = packed(kind, n);
			std::string out;
			const bool fine = kind == 0 ? expand(bytes(s), n, out) : kind == 0x10 ? unpack(bytes(s), out) : unpackLonger(bytes(s), out);
			sum.add(fine ? out : "broken");
		}
}

std::string u16(int v) { return {(char) v, (char) (v >> 8)}; }
std::string u32(uint32_t v) { return u16(v & 0xFFFF) + u16(v >> 16); }

// 16 tracks that play six samples, of 8 and 16 bits and compressed, with and without a loop
struct Tune
{
	std::string code, bank, waves;
	explicit Tune(int words)
	{
		std::string heads, defs, places, all;
		const size_t begin = 0x3C + 4 * 6;
		for (int i = 0; i < 6; i++)
		{
			std::string w{(char) (i % 3), (char) (i < 4)};
			w += join({u16(dice(9000, 32000)), u16(0), u16(dice(1, 9)), u32(words), u16(dice(0, 65535)), u16(dice(0, 88)), random(4 * (words + 9))});
			places += u32((uint32_t) (begin + all.size()));
			all += w;
			heads += "\1" + u16((int) (begin + defs.size())) + std::string(1, '\0');
			defs += u16(i) + u16(0) + std::string{60, 127, 127, 127, (char) dice(40, 127), (char) dice(0, 127)};
		}
		waves = std::string(0x38, '\0') + u32(6) + places + all;
		bank = std::string(0x38, '\0') + u32(6) + heads + defs;
		code = "\xFE" + u16(0xFFFF);
		for (int t = 1; t < 16; t++) // they share what follows, each with numbers of its own
			code += "\x93" + std::string(1, (char) t) + u16(3 + 5 * 15) + std::string(1, '\0');
		code += "\xA0\x81" + u16(0) + u16(5) + "\xA0\xC0" + u16(0) + u16(127) + "\xA0\xC1" + u16(60) + u16(110) + "\xD4" + std::string(1, '\0');
		for (int i = 0; i < 20; i++)
			code += std::string{(char) dice(30, 95), (char) dice(90, 127), (char) 0x81, (char) dice(0, 99)};
		code += "\xFC\xFF";
	}
	synth::Song::Data data() const
	{
		synth::Song::Data d;
		const std::string *from[] = {&code, &bank, &waves};
		synth::Bytes *to[] = {&d.code, &d.bank, &d.waves[0]};
		for (int i = 0; i < 3; i++)
			to[i]->data = at(*from[i]), to[i]->size = from[i]->size();
		d.start = d.base = 0, d.volume = 127;
		return d;
	}
};
void sound()
{
	Sum sum("sound");
	int16_t out[2 * 700];
	for (int i = 0; i < 12; i++)
	{
		const Tune tune(dice(1, 2000));
		synth::Song song(tune.data());
		song.seed = i + 1;
		for (int n = 0; n < 5 * synth::RATE;)
		{
			const int m = dice(1, 700);
			song.render(out, m);
			sum.add(out, 4 * m);
			n += m;
		}
	}
}

void speed(const char *name, const std::function<void()> &f)
{
	typedef std::chrono::steady_clock Clock;
	double best = 1e9, all = 0;
	for (int i = 0; i < 5 || (i < 200 && all < 300); i++)
	{
		const Clock::time_point start = Clock::now();
		f();
		const double ms = std::chrono::duration<double, std::milli>(Clock::now() - start).count();
		best = std::min(best, ms), all += ms;
	}
	printf("%-28s %8.3f ms\n", name, best);
}
void speeds() // of a place of 1024 x 1024 px
{
	const int W = 1024;
	const size_t N = W * W;
	std::atomic<bool> stop{false};
	const std::string a = junk(N), b = junk(N), tiles = junk(1024 * 32), palette = random(1024), soft = picture(W, W, 1), lz = packed(0x10, N);
	std::string out, makes, sprite(4 * N, '\0');
	for (int i = 0; i < 256; i++)
		makes += (char) (i ? dice(0, 2) : 0);
	for (int y = 300; y < 700; y++)
		for (int x = 300; x < 800; x++)
			sprite[4 * (y * W + x) + 3] = 1;
	std::vector<uint16_t> small(N);
	speed("bc1", [&] { bc1(at(soft), W, W, out, stop); });
	speed("shorten", [&] { shorten(at(soft), small.data(), N); });
	speed("columns", [&] {
		int top;
		std::vector<int> first, last;
		columns(at(sprite), W, W, top, first, last);
	});
	speed("trim, with a copy", [&] {
		int box[4];
		std::string s = sprite;
		trim(s, W, W, box);
	});
	speed("holes, two layers", [&] {
		volatile size_t n = holes(at(a), at(b), N);
		(void) n;
	});
	speed("water, two layers", [&] { water({{at(a), at(makes), W, W}, {at(b), at(makes), W, W}}, W, W, true, out); });
	speed("paint", [&] { paint(bytes(a), at(palette), out); });
	Cells c;
	c.w = c.h = W / 8;
	c.tiles = bytes(tiles);
	for (size_t i = 0; i < c.w * c.h; i++)
		c.entries.push_back(dice(0, 65535));
	uint8_t seen[256];
	speed("cells, numbers", [&] { cells(c, out, seen); });
	c.colours = at(palette);
	speed("cells, colours", [&] { cells(c, out, seen); });
	std::vector<Object> list;
	for (int i = 0; i < 256; i++)
		list.push_back({i % 16 * 64, i / 16 * 64, 64, 64, i * 64, 16 * (i % 16), i % 2 == 1, i % 4 > 1});
	speed("objects", [&] { objects(list, c.tiles, true, bytes(palette), W, W, out); });
	speed("unpack, 1 MB", [&] { unpack(bytes(lz), out); });
	const Tune tune(9000);
	int16_t block[2048];
	speed("tune, its first block", [&] { synth::Song(tune.data()).render(block, 1024); });
	synth::Song song(tune.data());
	song.render(block, 1024);
	speed("tune, a second of 16 voices", [&] {
		for (int i = 0; i < 32; i++)
			song.render(block, 1024);
	});
}

} // namespace

int main(int count, char **args)
{
	timing = count > 1 && !strcmp(args[1], "time");
	fprintf(stderr, "SIMD: %s\n", simd::NAME);
	if (timing)
		speeds();
	else
		pictures(), files(), sound();
}
