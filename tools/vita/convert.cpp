#include "convert.h"
#include <math.h>
#include <string.h>
#include <algorithm>

namespace convert
{

static size_t length(Bytes in) { return in.data[1] | in.data[2] << 8 | in.data[3] << 16; }

// Copies n bytes from `back` before the end; what lies before the beginning is 0. They may overlap.
static void copy(uint8_t *out, size_t &o, size_t back, size_t n)
{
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
				copy(out, o, (x & 0xFFF) + 1, std::min((x >> 12) + 3, n - o));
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
				copy(out, o, back + 1, std::min(len, n - o));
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
				copy(out, o, back ? back : 4096, std::min(many, size - o));
			}
	}
	result.resize(o);
	return true;
}

void cells(const Cells &c, std::string &out, uint8_t seen[256])
{
	size_t width = 8 * c.w, px = c.colours ? 4 : 1, size = c.four ? 32 : 64, line = size / 8;
	memset(seen, 0, 256);
	uint32_t colours[256] = {};
	if (c.colours)
		memcpy(colours + 1, c.colours + 4, 255 * 4); // the first is empty
	out.resize(width * 8 * c.h * px);
	uint8_t *numbers = (uint8_t *) &out[0];
	for (size_t ty = 0; ty < c.h; ty++)
		for (size_t tx = 0; tx < c.w; tx++)
		{
			uint32_t e = c.entries[ty * c.w + tx];
			size_t tile = c.from + ((e & 0x3FF) | e >> 16 << 10) * size;
			int bank = c.four ? (e >> 12 & 15) << 4 : 0, across = e & 0x400 ? 7 : 0, down = e & 0x800 ? 7 : 0;
			for (int y = 0; y < 8; y++)
			{
				uint8_t row[8];
				for (size_t i = 0, q = tile + y * line; i < line; i++, q++)
				{
					uint8_t b = q < c.tiles.size ? c.tiles.data[q] : 0;
					if (c.four)
					{
						row[2 * i] = b & 15 ? (b & 15) + bank : 0;
						row[2 * i + 1] = b >> 4 ? (b >> 4) + bank : 0;
					}
					else
						row[i] = b;
				}
				size_t at = (ty * 8 + (y ^ down)) * width + tx * 8;
				for (int x = 0; x < 8; x++)
				{
					uint8_t v = row[x ^ across];
					seen[v] = 1;
					if (c.colours)
						memcpy(numbers + 4 * (at + x), &colours[v], 4);
					else
						numbers[at + x] = v;
				}
			}
		}
}

void objects(const std::vector<Object> &list, Bytes tiles, bool four, Bytes colours, int w, int h, std::string &out)
{
	out.assign((size_t) w * h * 4, '\0');
	size_t count = colours.size / 4, line = four ? 4 : 8;
	if (!count)
		return;
	for (size_t i = list.size(); i-- > 0;)
	{
		const Object &o = list[i];
		for (int ty = 0; ty < o.h; ty++)
			for (int tx = 0; tx < o.w / 8; tx++)
			{
				int64_t from = o.start + ((int64_t) (ty / 8 * (o.w / 8) + tx) * 8 + ty % 8) * line;
				uint8_t *row = (uint8_t *) &out[0] + 4 * ((size_t) (o.y + (o.down ? o.h - 1 - ty : ty)) * w + o.x);
				for (int x = 0; x < 8; x++)
				{
					int64_t q = from + (four ? x / 2 : x);
					if (q < 0 || q >= (int64_t) tiles.size)
						break;
					size_t v = tiles.data[q];
					if (four)
						v = x & 1 ? v >> 4 : v & 15;
					if (!v)
						continue;
					v += o.colour;
					if (four)
						v %= count;
					if (v < count)
						memcpy(row + 4 * (o.across ? o.w - 1 - (tx * 8 + x) : tx * 8 + x), colours.data + 4 * v, 4);
				}
			}
	}
}

bool trim(std::string &rgba, int w, int h, int box[4])
{
	int x1 = w, y1 = h, x2 = -1, y2 = -1;
	for (int y = 0; y < h; y++)
		for (int x = 0; x < w; x++)
			if (rgba[4 * ((size_t) y * w + x) + 3])
			{
				x1 = std::min(x1, x), x2 = std::max(x2, x);
				y1 = std::min(y1, y), y2 = std::max(y2, y);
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
	for (const Layer &l : layers)
		for (size_t y = 0; y < std::min(h, l.h); y++)
			for (size_t x = 0; x < std::min(w, l.w); x++)
				if (uint8_t m = l.makes[l.index[y * l.w + x]])
					out[y * w + x] = m == 2 ? '\xFF' : '\0';
}

void paint(Bytes index, const uint8_t *colours, std::string &out)
{
	out.assign(4 * index.size, '\0');
	for (size_t i = 0; i < index.size; i++)
		if (index.data[i])
			memcpy(&out[4 * i], colours + 4 * index.data[i], 4);
}

size_t holes(const uint8_t *a, const uint8_t *b, size_t n)
{
	size_t count = 0;
	for (size_t i = 0; i < n; i++)
		count += !a[i] && (!b || !b[i]);
	return count;
}

void shorten(const uint8_t *rgba, uint16_t *out, size_t n)
{
	uint8_t five[256];
	for (int i = 0; i < 256; i++)
		five[i] = (uint8_t) floor(i / 255.0 * 31 + 0.5);
	for (size_t i = 0; i < n; i++, rgba += 4)
		out[i] = five[rgba[0]] << 11 | five[rgba[1]] << 6 | five[rgba[2]] << 1 | rgba[3] >> 7;
}

// Lowest and highest value of a channel in the block; the other way round if it falls where green rises
static void ends(const int *c, const int *green, int &first, int &last)
{
	int low = 255, high = 0, sum = 0, sumGreen = 0, both = 0;
	for (int i = 0; i < 16; i++)
	{
		low = std::min(low, c[i]), high = std::max(high, c[i]);
		sum += c[i], sumGreen += green[i], both += c[i] * green[i];
	}
	bool falls = both * 16 < sum * sumGreen;
	first = falls ? high : low, last = falls ? low : high;
}

static int coarse(int v, int steps) { return (int) (v * steps / 255.0 + 0.5); }

static void block(const int px[3][16], uint8_t *out)
{
	static const int STEPS[3] = {31, 63, 31}, CODE[4] = {1, 3, 2, 0}; // from the first colour of the line to the last
	int a[3], b[3];
	for (int k = 0; k < 3; k++)
	{
		ends(px[k], px[1], a[k], b[k]);
		a[k] = coarse(a[k], STEPS[k]), b[k] = coarse(b[k], STEPS[k]);
	}
	int first = a[0] << 11 | a[1] << 5 | a[2], last = b[0] << 11 | b[1] << 5 | b[2];
	if (first > last) // the other way round, black would be one of the four
		std::swap(first, last), std::swap(a, b);
	uint8_t rows[4] = {};
	if (first < last)
	{
		double from[3], d[3];
		for (int k = 0; k < 3; k++)
			from[k] = a[k] * 255.0 / STEPS[k], d[k] = b[k] * 255.0 / STEPS[k] - from[k];
		double scale = 3 / (d[0] * d[0] + d[1] * d[1] + d[2] * d[2]);
		for (int i = 0; i < 16; i++)
		{
			double t = ((px[0][i] - from[0]) * d[0] + (px[1][i] - from[1]) * d[1] + (px[2][i] - from[2]) * d[2]) * scale;
			rows[i / 4] |= CODE[std::max(0, std::min(3, (int) floor(t + 0.5)))] << 2 * (i % 4);
		}
	}
	const uint8_t head[4] = {(uint8_t) last, (uint8_t) (last >> 8), (uint8_t) first, (uint8_t) (first >> 8)};
	memcpy(out, head, 4);
	memcpy(out + 4, rows, 4);
}

void bc1(const uint8_t *rgba, size_t w, size_t h, std::string &out, const std::atomic<bool> &stop)
{
	out.resize((w + 3) / 4 * ((h + 3) / 4) * 8);
	uint8_t *to = (uint8_t *) &out[0];
	int px[3][16];
	for (size_t y = 0; y < h && !stop; y += 4)
		for (size_t x = 0; x < w; x += 4, to += 8)
		{
			for (int i = 0; i < 16; i++) // past the edge the last px again
			{
				const uint8_t *p = rgba + 4 * (std::min(y + i / 4, h - 1) * w + std::min(x + i % 4, w - 1));
				px[0][i] = p[0], px[1][i] = p[1], px[2][i] = p[2];
			}
			block(px, to);
		}
}

} // namespace convert
