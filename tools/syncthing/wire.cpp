#include "wire.h"
#include <string.h>
#include <algorithm>

namespace syncing {

void Out::varint(uint64_t v)
{
	for (; v > 127; v >>= 7)
		data += (char) (v | 128);
	data += (char) v;
}

void Out::number(int field, uint64_t v)
{
	if (!v)
		return;
	varint(field << 3);
	varint(v);
}

void Out::always(int field, const Bytes &v)
{
	varint(field << 3 | 2);
	varint(v.size());
	data += v;
}

void Out::bytes(int field, const Bytes &v)
{
	if (!v.empty())
		always(field, v);
}

bool In::varint(uint64_t &v)
{
	v = 0;
	for (int shift = 0; shift < 64 && at < end; shift += 7)
	{
		unsigned char c = *at++;
		v |= (uint64_t) (c & 127) << shift;
		if (c < 128)
			return true;
	}
	bad = true;
	return false;
}

bool In::next()
{
	uint64_t tag, size;
	if (bad || at >= end || !varint(tag))
		return false;
	field = (int) (tag >> 3);
	number = 0;
	from = at;
	length = 0;
	switch (tag & 7)
	{
	case 0:
		return varint(number);
	case 1:
		size = 8;
		break;
	case 2:
		if (!varint(size))
			return false;
		break;
	case 5:
		size = 4;
		break;
	default:
		bad = true;
		return false;
	}
	if (size > (uint64_t) (end - at))
	{
		bad = true;
		return false;
	}
	from = at;
	length = (size_t) size;
	at += length;
	return true;
}

Order compare(const Version &a, const Version &b)
{
	bool more = false, less = false;
	size_t i = 0, k = 0;
	while (i < a.size() || k < b.size())
		if (k == b.size() || (i < a.size() && a[i].first < b[k].first))
			more = more || a[i].second, i++;
		else if (i == a.size() || b[k].first < a[i].first)
			less = less || b[k].second, k++;
		else
		{
			more = more || a[i].second > b[k].second;
			less = less || a[i].second < b[k].second;
			i++, k++;
		}
	return more && less ? APART : more ? NEWER : less ? OLDER : SAME;
}

Version merge(const Version &a, const Version &b)
{
	Version out = a;
	for (const auto &c : b)
	{
		auto at = std::lower_bound(out.begin(), out.end(), std::make_pair(c.first, (uint64_t) 0));
		if (at != out.end() && at->first == c.first)
			at->second = std::max(at->second, c.second);
		else
			out.insert(at, c);
	}
	return out;
}

// Like Syncthing with the time as the least count, so that a device that has lost its list still goes on from its older files.
Version changed(Version v, uint64_t device, uint64_t now)
{
	uint64_t before = 0;
	for (const auto &c : v)
		if (c.first == device)
			before = c.second;
	return merge(v, Version(1, std::make_pair(device, std::max(before + 1, now))));
}

bool unlz4(const char *from, size_t length, size_t size, Bytes &to)
{
	const unsigned char *in = (const unsigned char *) from, *end = in + length;
	to.clear();
	to.reserve(size);
	auto more = [&](size_t &n) {
		if (n != 15)
			return true;
		for (unsigned char c = 255; c == 255; n += c)
		{
			if (in == end)
				return false;
			c = *in++;
		}
		return true;
	};
	while (in < end)
	{
		unsigned char token = *in++;
		size_t plain = token >> 4, again = token & 15;
		if (!more(plain) || plain > (size_t) (end - in) || plain > size - to.size())
			return false;
		to.append((const char *) in, plain);
		in += plain;
		if (in == end)
			break; // the last part has no copy
		if (end - in < 2)
			return false;
		size_t back = in[0] | in[1] << 8;
		in += 2;
		if (!more(again) || !back || back > to.size())
			return false;
		again += 4;
		if (again > size - to.size())
			return false;
		for (size_t at = to.size() - back; again--; at++)
			to += to[at];
	}
	return to.size() == size;
}

static const char LETTERS[] = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567";

static char check(const char *part) // of 13 letters
{
	int sum = 0;
	for (int i = 0; i < 13; i++)
	{
		int v = (int) (strchr(LETTERS, part[i]) - LETTERS) * (i % 2 ? 2 : 1);
		sum += v / 32 + v % 32;
	}
	return LETTERS[(32 - sum % 32) % 32];
}

Bytes idText(const Bytes &id)
{
	Bytes plain, out;
	int bits = 0;
	uint32_t held = 0;
	for (unsigned char c : id)
		for (held = held << 8 | c, bits += 8; bits >= 5; bits -= 5)
			plain += LETTERS[held >> (bits - 5) & 31];
	if (bits)
		plain += LETTERS[held << (5 - bits) & 31];
	if (plain.size() != 52)
		return "";
	for (int i = 0; i < 4; i++)
		out += plain.substr(i * 13, 13) + check(&plain[i * 13]);
	for (int i = 7; i > 0; i--)
		out.insert(i * 7, "-");
	return out;
}

bool idBytes(const Bytes &text, Bytes &id)
{
	Bytes plain;
	for (char c : text)
	{
		if (c == '-' || c == ' ')
			continue;
		c = c >= 'a' && c <= 'z' ? c - 32 : c == '0' ? 'O' : c == '1' ? 'I' : c == '8' ? 'B' : c; // as Syncthing forgives them
		if (!c || !strchr(LETTERS, c))
			return false;
		plain += c;
	}
	if (plain.size() != 56)
		return false;
	Bytes out;
	int bits = 0;
	uint32_t held = 0;
	for (int i = 0; i < 4; i++)
	{
		if (check(&plain[i * 14]) != plain[i * 14 + 13])
			return false;
		for (int k = 0; k < 13; k++)
		{
			held = held << 5 | (uint32_t) (strchr(LETTERS, plain[i * 14 + k]) - LETTERS);
			bits += 5;
			if (bits >= 8 && out.size() < 32)
				out += (char) (held >> (bits -= 8));
		}
	}
	id = out;
	return id.size() == 32;
}

uint64_t idShort(const Bytes &id)
{
	return (uint64_t) readBe(id.data(), 4) << 32 | readBe(id.data() + 4, 4);
}

Bytes be16(uint32_t v)
{
	const char b[] = {(char) (v >> 8), (char) v};
	return Bytes(b, 2);
}

Bytes be32(uint32_t v) { return be16(v >> 16) + be16(v); }

uint32_t readBe(const char *p, int bytes)
{
	uint32_t v = 0;
	while (bytes--)
		v = v << 8 | (unsigned char) *p++;
	return v;
}

}
