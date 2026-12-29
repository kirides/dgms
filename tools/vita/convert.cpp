#include "convert.h"
#include "simd.h"
#include <math.h>
#include <string.h>
#include <algorithm>

namespace convert
{

static size_t length(Bytes in) { return in.data[1] | in.data[2] << 8 | in.data[3] << 16; }

// Copies n bytes from `back` before the end; what lies before the beginning is 0. They may overlap. size: of all of out, up to which this may
// write, as what follows is not there yet
static void copy(uint8_t *out, size_t &o, size_t back, size_t n, size_t size)
{
	if (back >= 8 && back <= o && n + 8 <= size - o)
	{
		for (size_t i = 0; i < n; i += 8)
			memcpy(out + o + i, out + o + i - back, 8);
		o += n;
		return;
	}
	for (; n > 0; n--, o++)
		out[o] = back <= o ? out[o - back] : 0;
}

bool unpack(Bytes in, std::string &result)
{
	if (in.size < 4)
		return false;
	const uint8_t *s = in.data;
	size_t n = length(in), p = 4, o = 0;
	result.resize(n);
	uint8_t *out = (uint8_t *) &result[0];
	if (s[0] == 0x30)
	{
		while (o < n)
		{
			if (p >= in.size)
				return false;
			uint8_t f = s[p++];
			size_t many = std::min<size_t>((f & 127) + (f & 128 ? 3 : 1), n - o);
			if (p + (f & 128 ? 1 : many) > in.size)
				return false;
			if (f & 128)
				memset(out + o, s[p++], many);
			else
			{
				memcpy(out + o, s + p, many);
				p += many;
			}
			o += many;
		}
		return true;
	}
	while (o < n)
	{
		if (p >= in.size)
			return false;
		uint8_t flags = s[p++];
		for (int k = 0; k < 8 && o < n; k++, flags <<= 1)
			if (flags & 128)
			{
				if (p + 2 > in.size)
					return false;
				size_t x = s[p] << 8 | s[p + 1];
				p += 2;
				copy(out, o, (x & 0xFFF) + 1, std::min((x >> 12) + 3, n - o), n);
			}
			else
			{
				if (p >= in.size)
					return false;
				out[o++] = s[p++];
			}
	}
	return true;
}

bool unpackLonger(Bytes in, std::string &result)
{
	if (in.size < 4 || in.data[0] != 0x11)
		return false;
	const uint8_t *s = in.data;
	size_t n = length(in), p = 4, o = 0;
	result.resize(n);
	uint8_t *out = (uint8_t *) &result[0];
	while (o < n)
	{
		if (p >= in.size)
			return false;
		uint8_t flags = s[p++];
		for (int k = 0; k < 8 && o < n; k++, flags <<= 1)
			if (flags & 128)
			{
				if (p >= in.size)
					return false;
				size_t kind = s[p] >> 4, bytes = kind == 0 ? 3 : kind == 1 ? 4 : 2, len, back;
				if (p + bytes > in.size)
					return false;
				const uint8_t *b = s + p;
				if (kind == 0)
					len = (b[0] << 4 | b[1] >> 4) + 0x11, back = (b[1] & 15) << 8 | b[2];
				else if (kind == 1)
					len = ((b[0] & 15) << 12 | b[1] << 4 | b[2] >> 4) + 0x111, back = (b[2] & 15) << 8 | b[3];
				else
					len = kind + 1, back = (b[0] & 15) << 8 | b[1];
				p += bytes;
				copy(out, o, back + 1, std::min(len, n - o), n);
			}
			else
			{
				if (p >= in.size)
					return false;
				out[o++] = s[p++];
			}
	}
	return true;
}

bool expand(Bytes in, size_t size, std::string &result)
{
	const uint8_t *s = in.data;
	size_t p = 4, o = 0;
	result.resize(size);
	uint8_t *out = (uint8_t *) &result[0];
	while (o < size && p < in.size)
	{
		uint8_t flags = s[p++];
		for (int k = 0; k < 8 && o < size && p < in.size; k++, flags >>= 1)
			if (flags & 1)
				out[o++] = s[p++];
			else
			{
				if (p + 2 > in.size)
					return false;
				size_t a = s[p] | (s[p + 1] & 0xF0) << 4, many = (s[p + 1] & 15) + 3;
				p += 2;
				size_t back = (0xFEE + o - a) & 0xFFF;
				copy(out, o, back ? back : 4096, std::min(many, size - o), size);
			}
	}
	result.resize(o);
	return true;
}

bool backwards(Bytes in, size_t from, size_t stop, size_t want, std::string &result)
{
	if (from > in.size)
		return false;
	const uint8_t *s = in.data;
	want = std::min(want, from > stop ? (from - stop + 1) * 9 + 18 : 0); // two bytes become 18 at most
	result.resize(want);
	uint8_t *out = (uint8_t *) &result[0];
	size_t r = from, o = 0; // s[r - 1] is next; out is filled from its first byte on and turned round afterwards
	while (r > stop && o < want)
	{
		uint8_t flags = s[--r];
		for (int k = 0; k < 8 && r > stop && o < want; k++, flags <<= 1)
			if (flags & 128)
			{
				if (r < 2)
					return false;
				size_t x = s[r - 1] << 8 | s[r - 2];
				r -= 2;
				copy(out, o, (x & 0xFFF) + 3, std::min((x >> 12) + 3, want - o), want);
			}
			else
				out[o++] = s[--r];
	}
	result.resize(o);
	std::reverse(result.begin(), result.end());
	return true;
}

// Eight px of 4 bits as eight bytes, each more by `bank` unless it is 0
static uint64_t apart(uint32_t four, int bank)
{
	uint64_t v = four;
	v = (v | v << 16) & 0x0000FFFF0000FFFF;
	v = (v | v << 8) & 0x00FF00FF00FF00FF;
	v = (v | v << 4) & 0x0F0F0F0F0F0F0F0F;
	return v + ((v + 0x0F0F0F0F0F0F0F0F) >> 4 & 0x0101010101010101) * bank;
}

void cells(const Cells &c, std::string &out, uint8_t seen[256])
{
	const size_t width = 8 * c.w, px = c.colours ? 4 : 1, size = c.four ? 32 : 64, line = size / 8;
	memset(seen, 0, 256);
	uint8_t bytes[16][256]; // the same for each palette and two px, which is less to write down
	bool banks[16] = {};
	uint32_t colours[256] = {};
	if (c.colours)
		memcpy(colours + 1, c.colours + 4, 255 * 4); // the first is empty
	out.resize(width * 8 * c.h * px);
	uint8_t *numbers = (uint8_t *) &out[0];
	for (size_t ty = 0; ty < c.h; ty++)
		for (size_t tx = 0; tx < c.w; tx++)
		{
			const uint32_t e = c.entries[ty * c.w + tx];
			const size_t tile = c.from + ((e & 0x3FF) | e >> 16 << 10) * size;
			const int bank = e >> 12 & 15, down = e & 0x800 ? 7 : 0;
			uint8_t some[64] = {};
			const uint8_t *from = some; // what lies behind the end is 0
			if (tile + size <= c.tiles.size)
				from = c.tiles.data + tile;
			else if (tile < c.tiles.size)
				memcpy(some, c.tiles.data + tile, c.tiles.size - tile);
			if (c.four && !banks[bank])
			{
				banks[bank] = true;
				memset(bytes[bank], 0, 256);
			}
			for (int y = 0; y < 8; y++, from += line)
			{
				for (size_t i = 0; i < line; i++)
					(c.four ? bytes[bank] : seen)[from[i]] = 1;
				uint64_t row = c.four ? apart(simd::load32(from), bank << 4) : simd::load64(from);
				if (e & 0x400)
					row = __builtin_bswap64(row);
				uint8_t *to = numbers + px * ((ty * 8 + (y ^ down)) * width + tx * 8);
				if (!c.colours)
					memcpy(to, &row, 8);
				else
					for (int x = 0; x < 8; x++, row >>= 8)
						memcpy(to + 4 * x, &colours[row & 255], 4);
			}
		}
	for (int bank = 0; bank < 16; bank++)
		for (int b = 0; banks[bank] && b < 256; b++)
			if (bytes[bank][b])
				seen[b & 15 ? bank << 4 | (b & 15) : 0] = seen[b >> 4 ? bank << 4 | b >> 4 : 0] = 1;
}

void objects(const std::vector<Object> &list, Bytes tiles, bool four, Bytes colours, int w, int h, std::string &out)
{
	out.assign((size_t) w * h * 4, '\0');
	const size_t count = colours.size / 4;
	const int line = four ? 4 : 8;
	if (!count)
		return;
	for (size_t i = list.size(); i-- > 0;)
	{
		const Object &o = list[i];
		for (int ty = 0; ty < o.h; ty++)
			for (int tx = 0; tx < o.w / 8; tx++)
			{
				const int64_t from = o.start + ((int64_t) (ty / 8 * (o.w / 8) + tx) * 8 + ty % 8) * line;
				if (from < 0 || from >= (int64_t) tiles.size)
					continue;
				uint8_t some[8] = {};
				memcpy(some, tiles.data + from, std::min<size_t>(line, tiles.size - from));
				uint64_t row = four ? apart(simd::load32(some), 0) : simd::load64(some);
				if (!row)
					continue;
				if (o.across)
					row = __builtin_bswap64(row);
				uint8_t *to = (uint8_t *) &out[0] + 4 * ((size_t) (o.y + (o.down ? o.h - 1 - ty : ty)) * w + o.x + (o.across ? o.w - 8 - tx * 8 : tx * 8));
				for (; row; row >>= 8, to += 4)
				{
					size_t v = row & 255;
					if (!v)
						continue;
					v += o.colour;
					if (four && v >= count)
						v %= count;
					if (v < count)
						memcpy(to, colours.data + 4 * v, 4);
				}
			}
	}
}

bool trim(std::string &rgba, int w, int h, int box[4])
{
	int x1 = w, y1 = h, x2 = -1, y2 = -1;
	for (int y = 0; y < h; y++)
	{
		const uint8_t *row = (const uint8_t *) &rgba[0] + 4 * (size_t) y * w;
		const int x = simd::first(row, w);
		if (x == w)
			continue;
		x1 = std::min(x1, x), y1 = std::min(y1, y), y2 = y;
		x2 = std::max(x2, simd::last(row, w));
	}
	if (x2 < 0)
		return false;
	int width = x2 - x1 + 1, height = y2 - y1 + 1;
	for (int y = 0; y < height; y++)
		memmove(&rgba[4 * (size_t) y * width], &rgba[4 * ((size_t) (y + y1) * w + x1)], 4 * width);
	rgba.resize(4 * (size_t) width * height);
	box[0] = x1, box[1] = y1, box[2] = width, box[3] = height;
	return true;
}

void water(const std::vector<Layer> &layers, size_t w, size_t h, bool wet, std::string &out)
{
	out.assign(w * h, wet ? '\xFF' : '\0');
	uint8_t *to = (uint8_t *) &out[0];
	for (const Layer &l : layers)
	{
		uint8_t keep[256], set[256];
		for (int i = 0; i < 256; i++)
			keep[i] = l.makes[i] ? 0 : 0xFF, set[i] = l.makes[i] == 2 ? 0xFF : 0;
		const size_t width = std::min(w, l.w);
		for (size_t y = 0; y < std::min(h, l.h); y++)
		{
			const uint8_t *from = l.index + y * l.w;
			uint8_t *row = to + y * w;
			for (size_t x = 0; x < width;)
			{
				if (keep[0] && x + 8 <= width && !simd::load64(from + x)) // most of the upper layers
				{
					x += 8;
					continue;
				}
				for (const size_t end = std::min(x + 8, width); x < end; x++)
					row[x] = (row[x] & keep[from[x]]) | set[from[x]];
			}
		}
	}
}

void paint(Bytes index, const uint8_t *colours, std::string &out)
{
	uint32_t all[256] = {};
	memcpy(all + 1, colours + 4, 255 * 4); // the first is empty
	out.resize(4 * index.size);
	uint8_t *to = (uint8_t *) &out[0];
	for (size_t i = 0; i < index.size; i++)
		memcpy(to + 4 * i, &all[index.data[i]], 4);
}

size_t holes(const uint8_t *a, const uint8_t *b, size_t n) { return simd::holes(a, b, n); }
void shorten(const uint8_t *rgba, uint16_t *out, size_t n) { simd::shorten(rgba, out, n); }

void columns(const uint8_t *rgba, int w, int h, int &top, std::vector<int> &first, std::vector<int> &last)
{
	first.assign(w, -1);
	last.assign(w, -1);
	for (top = 0; top < h && simd::first(rgba + 4 * (size_t) top * w, w) == w;)
		top++;
	for (int y = top; y < h; y++)
		simd::columns(rgba + 4 * (size_t) y * w, w, y, first.data(), last.data());
}

static const int STEPS[3] = {31, 63, 31};

// The rows of a block between the colours a and b as src/bc1.lua has them. Only for px in the middle between two of the four colours: there
// its rounding decides.
static void between(const uint8_t *px, const int a[3], const int b[3], uint8_t rows[4])
{
	static const int CODE[4] = {1, 3, 2, 0}; // from the first colour of the line to the last
	double from[3], d[3];
	for (int k = 0; k < 3; k++)
		from[k] = a[k] * 255.0 / STEPS[k], d[k] = b[k] * 255.0 / STEPS[k] - from[k];
	const double scale = 3 / (d[0] * d[0] + d[1] * d[1] + d[2] * d[2]);
	memset(rows, 0, 4);
	for (int i = 0; i < 16; i++, px += 4)
	{
		const double t = ((px[0] - from[0]) * d[0] + (px[1] - from[1]) * d[1] + (px[2] - from[2]) * d[2]) * scale;
		rows[i / 4] |= CODE[std::max(0, std::min(3, (int) floor(t + 0.5)))] << 2 * (i % 4);
	}
}

// Swaps them if it is so, without a jump: it is about as often so as not, which processors guess badly
static void change(bool so, int &a, int &b)
{
	const int both = (a ^ b) & -(int) so;
	a ^= both, b ^= both;
}

// px: 16, one after the other
static void block(const uint8_t *px, uint8_t *out)
{
	simd::Range r;
	simd::measure(px, r);
	int a[3], b[3];
	for (int k = 0; k < 3; k++)
	{
		a[k] = (r.low[k] * STEPS[k] + 127) / 255, b[k] = (r.high[k] * STEPS[k] + 127) / 255; // the nearest step
		change(r.green[k] * 16 < r.sum[k] * r.sum[1], a[k], b[k]); // it falls where green rises
	}
	int first = a[0] << 11 | a[1] << 5 | a[2], last = b[0] << 11 | b[1] << 5 | b[2];
	const bool wrong = first > last; // so black would be one of the four
	change(wrong, first, last);
	for (int k = 0; k < 3; k++)
		change(wrong, a[k], b[k]);
	uint8_t rows[4] = {};
	if (first < last)
	{
		// How far a px is on the way from a to b, t = 3 (px - a) (b - a) / (b - a)^2, without fractions: with w = (b - a) * PART, where
		// PART = 1953 / STEPS, t is at least 1/2, 3/2 or 5/2 when px w is at least 85 (6 a PART w + (1, 3 or 5) w^2) / 3906.
		static const int PART[3] = {63, 31, 63};
		int w[3], limit[3], tie[3], square = 0, begin = 0;
		for (int k = 0; k < 3; k++)
		{
			w[k] = (b[k] - a[k]) * PART[k];
			square += w[k] * w[k];
			begin += 6 * a[k] * PART[k] * w[k];
		}
		for (int i = 0; i < 3; i++)
		{
			const int least = begin + (2 * i + 1) * square; // below 2^27, but 85 times as much would not fit
			int whole = least / 3906, rest = least % 3906;
			if (rest < 0)
				whole--, rest += 3906;
			limit[i] = 85 * whole + (85 * rest + 3905) / 3906; // rounded up
			tie[i] = rest ? INT32_MIN : limit[i];
		}
		if (!simd::choose(px, w, limit, tie, rows))
			between(px, a, b, rows);
	}
	const uint8_t head[4] = {(uint8_t) last, (uint8_t) (last >> 8), (uint8_t) first, (uint8_t) (first >> 8)};
	memcpy(out, head, 4);
	memcpy(out + 4, rows, 4);
}

void bc1(const uint8_t *rgba, size_t w, size_t h, std::string &out, const std::atomic<bool> &stop)
{
	out.resize((w + 3) / 4 * ((h + 3) / 4) * 8);
	uint8_t *to = (uint8_t *) &out[0], px[64];
	for (size_t y = 0; y < h && !stop; y += 4)
		for (size_t x = 0; x < w; x += 4, to += 8)
		{
			if (x + 4 <= w && y + 4 <= h)
				for (int i = 0; i < 4; i++)
					memcpy(px + 16 * i, rgba + 4 * ((y + i) * w + x), 16);
			else
				for (int i = 0; i < 16; i++) // past the edge the last px again
					memcpy(px + 4 * i, rgba + 4 * (std::min(y + i / 4, h - 1) * w + std::min(x + i % 4, w - 1)), 4);
			block(px, to);
		}
}

} // namespace convert
