// love.data: packing, checksums, hex and base64, and numbers out of bytes
#include "love/api.h"
#include "lz4.h"
#include "lz4hc.h"
#include <algorithm>
#include <array>
#include <cmath>
#include <zlib.h>

namespace dgms::love {
namespace {

int give(lua_State *L, const char *kind, std::string s)
{
	if (!strcmp(kind, "string")) {
		push(L, s);
		return 1;
	}
	Ref<ByteData> d(new ByteData);
	d->b.assign(s.begin(), s.end());
	push(L, d.get());
	return 1;
}

std::string deflated(const std::string &s, int bits, int level)
{
	z_stream z{};
	if (deflateInit2(&z, level < 0 ? Z_DEFAULT_COMPRESSION : level, Z_DEFLATED, bits, 8, Z_DEFAULT_STRATEGY) != Z_OK) fail("cannot compress");
	std::string out(deflateBound(&z, uLong(s.size())) + 32, 0);
	z.next_in = reinterpret_cast<Bytef *>(const_cast<char *>(s.data()));
	z.avail_in = uInt(s.size());
	z.next_out = reinterpret_cast<Bytef *>(out.data());
	z.avail_out = uInt(out.size());
	deflate(&z, Z_FINISH);
	out.resize(z.total_out);
	deflateEnd(&z);
	return out;
}
std::string inflated(const std::string &s, int bits)
{
	z_stream z{};
	if (inflateInit2(&z, bits) != Z_OK) fail("cannot decompress");
	std::string out(std::max<size_t>(s.size() * 4, 1024), 0);
	z.next_in = reinterpret_cast<Bytef *>(const_cast<char *>(s.data()));
	z.avail_in = uInt(s.size());
	int r = Z_OK;
	while (r == Z_OK) {
		if (z.total_out == out.size()) out.resize(out.size() * 2);
		z.next_out = reinterpret_cast<Bytef *>(out.data()) + z.total_out;
		z.avail_out = uInt(out.size() - z.total_out);
		r = inflate(&z, Z_NO_FLUSH);
		if (r == Z_BUF_ERROR && z.avail_out == 0) r = Z_OK;
	}
	out.resize(z.total_out);
	inflateEnd(&z);
	if (r != Z_STREAM_END) fail("Could not decompress data: it is broken or cut off");
	return out;
}
int bitsOf(const std::string &f)
{
	if (f == "zlib") return 15;
	if (f == "gzip") return 31;
	if (f == "deflate") return -15;
	fail("Invalid compressed data format: %s", f.c_str());
}

int compress(lua_State *L) // kind, format, data, level
{
	std::string format = str(L, 2), s = bytesOf(L, 3);
	int level = int(number(L, 4, -1));
	std::string out;
	if (format == "lz4") {
		uint32_t n = uint32_t(s.size());
		out.resize(4 + size_t(LZ4_compressBound(int(n))));
		for (int i = 0; i < 4; i++) out[size_t(i)] = char(n >> (8 * i));
		int got = level > 8 ? LZ4_compress_HC(s.data(), out.data() + 4, int(n), int(out.size()) - 4, 9) : LZ4_compress_default(s.data(), out.data() + 4, int(n), int(out.size()) - 4);
		if (got <= 0) fail("Could not LZ4-compress data.");
		out.resize(4 + size_t(got));
	} else
		out = deflated(s, bitsOf(format), level);
	return give(L, luaL_checkstring(L, 1), std::move(out));
}
int decompress(lua_State *L)
{
	std::string format = str(L, 2), s = bytesOf(L, 3), out;
	if (format == "lz4") {
		if (s.size() < 4) fail("Invalid LZ4-compressed data size.");
		uint32_t n = 0;
		for (int i = 0; i < 4; i++) n |= uint32_t(uint8_t(s[size_t(i)])) << (8 * i);
		if (n > (1u << 30)) fail("Invalid LZ4-compressed data size.");
		out.resize(n);
		if (LZ4_decompress_safe(s.data() + 4, out.data(), int(s.size()) - 4, int(n)) < 0) fail("Could not decompress LZ4-compressed data.");
	} else
		out = inflated(s, bitsOf(format));
	return give(L, luaL_checkstring(L, 1), std::move(out));
}

uint32_t left(uint32_t v, int n) { return v << n | v >> (32 - n); }
uint32_t right(uint32_t v, int n) { return v >> n | v << (32 - n); }
std::vector<uint8_t> padded(const std::string &s, bool big)
{
	std::vector<uint8_t> b(s.begin(), s.end());
	b.push_back(0x80);
	while (b.size() % 64 != 56) b.push_back(0);
	uint64_t n = uint64_t(s.size()) * 8;
	for (int i = 0; i < 8; i++) b.push_back(uint8_t(n >> (big ? 56 - 8 * i : 8 * i)));
	return b;
}
std::string md5(const std::string &s)
{
	static const int turn[] = {7, 12, 17, 22, 5, 9, 14, 20, 4, 11, 16, 23, 6, 10, 15, 21};
	std::array<uint32_t, 64> k;
	for (int i = 0; i < 64; i++) k[size_t(i)] = uint32_t(std::floor(std::fabs(std::sin(i + 1.0)) * 4294967296.0));
	uint32_t h[] = {0x67452301, 0xefcdab89, 0x98badcfe, 0x10325476};
	auto b = padded(s, false);
	for (size_t at = 0; at < b.size(); at += 64) {
		uint32_t w[16], x[4];
		for (size_t i = 0; i < 16; i++) w[i] = uint32_t(b[at + i * 4]) | uint32_t(b[at + i * 4 + 1]) << 8 | uint32_t(b[at + i * 4 + 2]) << 16 | uint32_t(b[at + i * 4 + 3]) << 24;
		memcpy(x, h, sizeof x);
		for (int i = 0; i < 64; i++) {
			uint32_t f;
			int g;
			if (i < 16) f = (x[1] & x[2]) | (~x[1] & x[3]), g = i;
			else if (i < 32) f = (x[3] & x[1]) | (~x[3] & x[2]), g = (5 * i + 1) % 16;
			else if (i < 48) f = x[1] ^ x[2] ^ x[3], g = (3 * i + 5) % 16;
			else f = x[2] ^ (x[1] | ~x[3]), g = 7 * i % 16;
			uint32_t t = x[3];
			x[3] = x[2];
			x[2] = x[1];
			x[1] += left(x[0] + f + k[size_t(i)] + w[g], turn[i / 16 * 4 + i % 4]);
			x[0] = t;
		}
		for (int i = 0; i < 4; i++) h[i] += x[i];
	}
	std::string out;
	for (uint32_t v : h)
		for (int i = 0; i < 4; i++) out += char(v >> (8 * i));
	return out;
}
std::string sha1(const std::string &s)
{
	uint32_t h[] = {0x67452301, 0xefcdab89, 0x98badcfe, 0x10325476, 0xc3d2e1f0};
	auto b = padded(s, true);
	for (size_t at = 0; at < b.size(); at += 64) {
		uint32_t w[80], x[5];
		for (size_t i = 0; i < 16; i++) w[i] = uint32_t(b[at + i * 4]) << 24 | uint32_t(b[at + i * 4 + 1]) << 16 | uint32_t(b[at + i * 4 + 2]) << 8 | b[at + i * 4 + 3];
		for (int i = 16; i < 80; i++) w[i] = left(w[i - 3] ^ w[i - 8] ^ w[i - 14] ^ w[i - 16], 1);
		memcpy(x, h, sizeof x);
		for (int i = 0; i < 80; i++) {
			uint32_t f = i < 20 ? (x[1] & x[2]) | (~x[1] & x[3]) : i < 40 ? x[1] ^ x[2] ^ x[3] : i < 60 ? (x[1] & x[2]) | (x[1] & x[3]) | (x[2] & x[3]) : x[1] ^ x[2] ^ x[3];
			static const uint32_t k[] = {0x5a827999, 0x6ed9eba1, 0x8f1bbcdc, 0xca62c1d6};
			uint32_t t = left(x[0], 5) + f + x[4] + k[i / 20] + w[i];
			x[4] = x[3];
			x[3] = x[2];
			x[2] = left(x[1], 30);
			x[1] = x[0];
			x[0] = t;
		}
		for (int i = 0; i < 5; i++) h[i] += x[i];
	}
	std::string out;
	for (uint32_t v : h)
		for (int i = 3; i >= 0; i--) out += char(v >> (8 * i));
	return out;
}
std::string sha256(const std::string &s)
{
	static const uint32_t table[72] = { // 64 constants, then the 8 it begins with
		0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
		0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
		0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
		0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
		0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
		0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
		0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
		0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
		0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19,
	};
	uint32_t h[8];
	memcpy(h, table + 64, sizeof h);
	auto b = padded(s, true);
	for (size_t at = 0; at < b.size(); at += 64) {
		uint32_t w[64], x[8];
		for (size_t i = 0; i < 16; i++) w[i] = uint32_t(b[at + i * 4]) << 24 | uint32_t(b[at + i * 4 + 1]) << 16 | uint32_t(b[at + i * 4 + 2]) << 8 | b[at + i * 4 + 3];
		for (int i = 16; i < 64; i++) w[i] = w[i - 16] + (right(w[i - 15], 7) ^ right(w[i - 15], 18) ^ w[i - 15] >> 3) + w[i - 7] + (right(w[i - 2], 17) ^ right(w[i - 2], 19) ^ w[i - 2] >> 10);
		memcpy(x, h, sizeof x);
		for (int i = 0; i < 64; i++) {
			uint32_t t1 = x[7] + (right(x[4], 6) ^ right(x[4], 11) ^ right(x[4], 25)) + ((x[4] & x[5]) ^ (~x[4] & x[6])) + table[i] + w[i];
			uint32_t t2 = (right(x[0], 2) ^ right(x[0], 13) ^ right(x[0], 22)) + ((x[0] & x[1]) ^ (x[0] & x[2]) ^ (x[1] & x[2]));
			for (int j = 7; j > 0; j--) x[j] = x[j - 1];
			x[4] += t1;
			x[0] = t1 + t2;
		}
		for (int i = 0; i < 8; i++) h[i] += x[i];
	}
	std::string out;
	for (uint32_t v : h)
		for (int i = 3; i >= 0; i--) out += char(v >> (8 * i));
	return out;
}
int hash(lua_State *L) // kind, function, data
{
	std::string f = str(L, 2), s = bytesOf(L, 3), out;
	if (f == "md5") out = md5(s);
	else if (f == "sha1") out = sha1(s);
	else if (f == "sha256") out = sha256(s);
	else fail("Invalid hash function: %s", f.c_str());
	return give(L, luaL_checkstring(L, 1), out);
}

const char *const B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
int encode(lua_State *L)
{
	std::string f = str(L, 2), s = bytesOf(L, 3), out;
	if (f == "hex") {
		for (uint8_t c : s) {
			out += "0123456789abcdef"[c >> 4];
			out += "0123456789abcdef"[c & 15];
		}
	} else {
		for (size_t i = 0; i < s.size(); i += 3) {
			uint32_t v = 0;
			for (size_t j = 0; j < 3; j++) v = v << 8 | (i + j < s.size() ? uint8_t(s[i + j]) : 0);
			for (size_t j = 0; j < 4; j++) out += i + j > s.size() ? '=' : B64[v >> (18 - 6 * j) & 63];
		}
	}
	return give(L, luaL_checkstring(L, 1), out);
}
int decode(lua_State *L)
{
	std::string f = str(L, 2), s = bytesOf(L, 3), out;
	if (f == "hex") {
		auto v = [](char c) { return c >= 'a' ? c - 'a' + 10 : c >= 'A' ? c - 'A' + 10 : c - '0'; };
		for (size_t i = 0; i + 1 < s.size(); i += 2) out += char(v(s[i]) << 4 | v(s[i + 1]));
	} else {
		uint32_t v = 0;
		int bits = 0;
		for (char c : s) {
			const char *p = c ? strchr(B64, c) : nullptr;
			if (!p) continue;
			v = v << 6 | uint32_t(p - B64);
			if ((bits += 6) >= 8) out += char(v >> (bits -= 8));
		}
	}
	return give(L, luaL_checkstring(L, 1), out);
}

// The formats of string.pack in Lua 5.3, as far as fixed sizes go
int unpack(lua_State *L) // format, data, from
{
	const char *f = luaL_checkstring(L, 1);
	Data *d = to<Data>(L, 2);
	size_t n;
	const uint8_t *s = d ? d->bytes() : reinterpret_cast<const uint8_t *>(luaL_checklstring(L, 2, &n));
	if (d) n = d->size();
	size_t at = size_t(number(L, 3, 1)) - 1;
	bool little = true;
	int out = 0;
	auto need = [&](size_t k) {
		if (at + k > n) fail("data string too short");
		at += k;
		return s + at - k;
	};
	auto whole = [&](size_t k) {
		const uint8_t *p = need(k);
		uint64_t v = 0;
		for (size_t i = 0; i < k; i++) v |= uint64_t(p[little ? i : k - 1 - i]) << (8 * i);
		return v;
	};
	for (; *f; f++) {
		char c = *f;
		size_t k = 0;
		while (f[1] >= '0' && f[1] <= '9' && strchr("iIs", c)) k = k * 10 + size_t(*++f - '0');
		luaL_checkstack(L, 2, "too many results");
		auto sign = [&](size_t w) { uint64_t v = whole(w); return double(int64_t(v << (64 - 8 * w)) >> (64 - 8 * w)); };
		switch (c) {
		case '<': case '=': little = true; continue;
		case '>': little = false; continue;
		case ' ': case '!': continue;
		case 'x': need(1); continue;
		case 'b': lua_pushnumber(L, sign(1)); break;
		case 'B': lua_pushnumber(L, double(whole(1))); break;
		case 'h': lua_pushnumber(L, sign(2)); break;
		case 'H': lua_pushnumber(L, double(whole(2))); break;
		case 'i': lua_pushnumber(L, sign(k ? k : 4)); break;
		case 'I': lua_pushnumber(L, double(whole(k ? k : 4))); break;
		case 'l': case 'j': lua_pushnumber(L, sign(8)); break;
		case 'L': case 'J': case 'T': lua_pushnumber(L, double(whole(8))); break;
		case 'f': { uint32_t v = uint32_t(whole(4)); float x; memcpy(&x, &v, 4); lua_pushnumber(L, x); break; }
		case 'd': case 'n': { uint64_t v = whole(8); double x; memcpy(&x, &v, 8); lua_pushnumber(L, x); break; }
		case 's': { size_t w = size_t(whole(k ? k : 8)); const uint8_t *p = need(w); lua_pushlstring(L, reinterpret_cast<const char *>(p), w); break; }
		case 'z': { const uint8_t *p = s + at; size_t w = strnlen(reinterpret_cast<const char *>(p), n - at); need(w + 1); lua_pushlstring(L, reinterpret_cast<const char *>(p), w); break; }
		default: fail("invalid format option '%c'", c);
		}
		out++;
	}
	lua_pushnumber(L, double(at + 1));
	return out + 1;
}

int newByteData(lua_State *L)
{
	Ref<ByteData> d(new ByteData);
	if (lua_type(L, 1) == LUA_TNUMBER) d->b.resize(size_t(lua_tonumber(L, 1)));
	else {
		std::string s = bytesOf(L, 1);
		size_t at = size_t(number(L, 2, 0)), n = size_t(number(L, 3, double(s.size() - std::min(at, s.size()))));
		if (at + n > s.size()) fail("Offset and size arguments must fit within the given data.");
		d->b.assign(s.begin() + long(at), s.begin() + long(at + n));
	}
	push(L, d.get());
	return 1;
}

int getPointer(lua_State *L)
{
	lua_pushlightuserdata(L, check<Data>(L, 1, "Data")->bytes());
	return 1;
}
int getSize(lua_State *L)
{
	lua_pushnumber(L, double(check<Data>(L, 1, "Data")->size()));
	return 1;
}
int getString(lua_State *L)
{
	Data *d = check<Data>(L, 1, "Data");
	size_t at = size_t(number(L, 2, 0)), n = size_t(number(L, 3, double(d->size() - at)));
	if (at + n > d->size()) fail("Offset and size arguments must fit within the Data's size.");
	lua_pushlstring(L, reinterpret_cast<char *>(d->bytes()) + at, n);
	return 1;
}
int clone(lua_State *L)
{
	Data *d = check<Data>(L, 1, "Data");
	Ref<ByteData> c;
	if (auto *i = dynamic_cast<ImageData *>(d)) {
		Ref<ImageData> n = newPicture(i->w, i->h, i->format);
		c = Ref<ByteData>(n.get());
	} else if (auto *f = dynamic_cast<FileData *>(d)) {
		auto *n = new FileData;
		n->name = f->name;
		c = Ref<ByteData>(n);
	} else
		c = Ref<ByteData>(new ByteData);
	c->b.assign(d->bytes(), d->bytes() + d->size());
	push(L, c.get());
	return 1;
}
int fileName(lua_State *L)
{
	push(L, check<FileData>(L, 1, "FileData")->name);
	return 1;
}
int extension(lua_State *L)
{
	const std::string &n = check<FileData>(L, 1, "FileData")->name;
	size_t dot = n.rfind('.');
	push(L, dot == std::string::npos ? "" : n.substr(dot + 1));
	return 1;
}

} // namespace

void openData(lua_State *L)
{
	static const luaL_Reg all[] = {{"compress", safe<compress>}, {"decompress", safe<decompress>}, {"hash", safe<hash>}, {"encode", safe<encode>}, {"decode", safe<decode>}, {"unpack", safe<unpack>}, {"newByteData", safe<newByteData>}, {nullptr, nullptr}};
	part(L, "data", all);
	static const luaL_Reg of[] = {{"getPointer", safe<getPointer>}, {"getSize", safe<getSize>}, {"getString", safe<getString>}, {"clone", safe<clone>}, {nullptr, nullptr}};
	const char *pointer = "local t = ... local ok, ffi = pcall(require, 'ffi') if ok then function t.getFFIPointer(d) return ffi.cast('uint8_t*', d:getPointer()) end end";
	for (const char *t : {"ByteData", "FileData", "ImageData", "CompressedImageData", "SoundData"}) methods(L, t, of, pointer);
	static const luaL_Reg file[] = {{"getFilename", safe<fileName>}, {"getExtension", safe<extension>}, {nullptr, nullptr}};
	methods(L, "FileData", file);
}

} // namespace dgms::love
