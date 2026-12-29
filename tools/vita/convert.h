// What src/rom and src/ui do with the px of a game, in C++: nothing here knows Lua, and everything may run on any thread. The results are the
// same bytes as those of the Lua code (tests/test_native.lua). A function that returns false was given a broken file.
#pragma once
#include <stddef.h>
#include <stdint.h>
#include <atomic>
#include <string>
#include <vector>

namespace convert
{

struct Bytes
{
	const uint8_t *data = nullptr;
	size_t size = 0;
};

// src/rom/lz.lua: types 0x10 and 0x30, type 0x11; src/rom/okumura.lua: M.expand, M.backwards
bool unpack(Bytes in, std::string &out);
bool unpackLonger(Bytes in, std::string &out);
bool expand(Bytes in, size_t size, std::string &out);
// from: the packed bytes end there, stop: they begin there; want: how many bytes at the end are wanted, there may be fewer
bool backwards(Bytes in, size_t from, size_t stop, size_t want, std::string &out);

// A picture of w x h cells of 8 x 8 px. entries: as the console has them (10 bits number, 2 bits mirrored, 4 bits row of the palette), from
// bit 16 on more of the number. colours: 256 of 4 bytes, or null: one byte for each px, the number of its colour. seen: which numbers occur.
struct Cells
{
	std::vector<uint32_t> entries;
	size_t w = 0, h = 0, from = 0;
	Bytes tiles;
	bool four = true; // bits for a px, else eight
	const uint8_t *colours = nullptr;
};
void cells(const Cells &c, std::string &out, uint8_t seen[256]);

// Sprites of the console laid over each other, the first on top
struct Object
{
	int x, y, w, h;
	int64_t start; // byte of the tiles
	int colour;    // the first one of its palette
	bool across, down; // mirrored
};
void objects(const std::vector<Object> &list, Bytes tiles, bool four, Bytes colours, int w, int h, std::string &out);
// Takes the empty border away. box: x, y, w, h of what is left; false: there is nothing
bool trim(std::string &rgba, int w, int h, int box[4]);

// Water (src/ui/water.lua). makes: for each colour 0: leaves what is below, 1: dry, 2: wet
struct Layer
{
	const uint8_t *index, *makes;
	size_t w, h;
};
void water(const std::vector<Layer> &layers, size_t w, size_t h, bool wet, std::string &out);

void paint(Bytes index, const uint8_t *colours, std::string &out);
size_t holes(const uint8_t *a, const uint8_t *b, size_t n);
void shorten(const uint8_t *rgba, uint16_t *out, size_t n); // to rgb5a1, as src/gfx.lua
// first, last: the line in which the px of each column begin and end, -1: there are none; top: the first line with px, h: none
void columns(const uint8_t *rgba, int w, int h, int &top, std::vector<int> &first, std::vector<int> &last);
void bc1(const uint8_t *rgba, size_t w, size_t h, std::string &out, const std::atomic<bool> &stop); // src/bc1.lua

} // namespace convert
