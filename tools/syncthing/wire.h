// The formats of Syncthing's protocol (https://docs.syncthing.net/specs/bep-v1): protocol buffers, LZ4 blocks, device ids.
// Nothing here knows of files or the network.
#pragma once
#include <stdint.h>
#include <string>
#include <vector>

namespace syncing {

typedef std::string Bytes;

// Writes a message, field by field. Fields that are 0 or empty are left out, as proto3 does.
class Out
{
public:
	Bytes data;
	void number(int field, uint64_t v);
	void bytes(int field, const Bytes &v);
	void message(int field, const Out &m) { always(field, m.data); } // also an empty one

private:
	void varint(uint64_t v);
	void always(int field, const Bytes &v);
};

// Reads one: while (in.next()) switch (in.field) ... After a damaged message `bad` is set and next() is false.
class In
{
public:
	In(const char *data, size_t size) : at(data), end(data + size) {}
	explicit In(const Bytes &b) : at(b.data()), end(b.data() + b.size()) {}
	bool next();
	Bytes bytes() const { return Bytes(from, length); }
	In message() const { return In(from, length); }
	int field = 0;
	uint64_t number = 0;
	bool bad = false;

private:
	bool varint(uint64_t &v);
	const char *at, *end, *from = nullptr;
	size_t length = 0;
};

// How often each device has changed a file: { device, count }, by device
typedef std::vector<std::pair<uint64_t, uint64_t>> Version;
enum Order { SAME, OLDER, NEWER, APART };
Order compare(const Version &a, const Version &b); // NEWER: a goes on from b
Version merge(const Version &a, const Version &b);
Version changed(Version v, uint64_t device, uint64_t now);

// size: of the text, as sent before the block. False when the block is damaged.
bool unlz4(const char *from, size_t length, size_t size, Bytes &to);

// The 32 bytes of a device id as Syncthing shows it, ABCDEFG-..., and back. False when it is mistyped.
Bytes idText(const Bytes &id);
bool idBytes(const Bytes &text, Bytes &id);
uint64_t idShort(const Bytes &id);

Bytes be16(uint32_t v);
Bytes be32(uint32_t v);
uint32_t readBe(const char *p, int bytes);

}
