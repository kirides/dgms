// The synthesizer of src/synth.lua in C++, for the PS Vita: the same sound, note for note. Whatever changes there has to change here;
// tools/synth_compare.lua compares them. Nothing in here knows LÖVE, Lua or threads.
#pragma once
#include <stddef.h>
#include <stdint.h>
#include <map>
#include <memory>
#include <vector>

namespace synth
{

const int RATE = 32768;

// Bytes that belong to somebody else and stay until the song is gone. What lies behind the end is `none`.
struct Bytes
{
	const uint8_t *data = nullptr;
	size_t size = 0;
	int u8(size_t at, int none = 0) const { return at < size ? data[at] : none; }
	int u16(size_t at) const { return u8(at) | u8(at + 1) << 8; }
	int s16(size_t at) const { return (int16_t) u16(at); }
	uint32_t u32(size_t at) const { return (uint32_t) u16(at) | (uint32_t) u16(at + 2) << 16; }
};

struct Wave
{
	int timer = 0, lead = 3, count = 0, loop = -1; // what the sound unit counts for a sample; what passes before the first; loop: its first sample, -1: none
	std::vector<int16_t> samples; // one more than count: what follows the last one
};

enum Kind { SAMPLE, PULSE, NOISE };

struct Instrument
{
	Kind kind;
	int duty, base, attack, decay, sustain, release, pan;
	const Wave *wave;
};

struct Voice;
struct Track
{
	int pc = 0, wait = 0, program = 0, volume = 127, expression = 127, pan = 0, bend = 0, range = 2, transpose = 0;
	int portaKey = 60, portaTime = 0, sweep = 0, modType = 0, modDepth = 0, modSpeed = 16, modRange = 1, modDelay = 0, priority = 64;
	int attack = -1, decay = -1, sustain = -1, release = -1; // -1: as the instrument says
	int first = 0;
	bool noteWait = true, porta = false, tie = false, ended = false;
	struct Loop { int pc, left; };
	std::vector<int> stack;
	std::vector<Loop> loops;
	std::shared_ptr<Voice> waitFor, tied;
};

enum Stage { ATTACK, DECAY, SUSTAIN, RELEASE };

struct Voice
{
	Track *track;
	Instrument def;
	int key, amp = -723 * 128, priority, velocity = 0, length = 0;
	int attack, decay, sustain, release;
	int sweep = 0, swept = 0, sweepLength = 0, lfoWait = 0, lfo = 0, channel = 0, loud = 127 * 16;
	int bend = 0, volume = 0, pan = 0, modType = 0, modDepth = 0, modSpeed = 0, modRange = 0, modDelay = 0; // what it took over from its track
	double step = 0, lead = 0;
	Stage stage = ATTACK;
	bool done = false, timed = false, sweepBySong = false; // timed: it ends after `length` ticks
	bool ended = false, closing = false; // the sample is over; it was at the last step
	float left = 0, right = 0;
	int place = 0; // in the wave, and
	uint32_t part = 0; // how far on the way to the next sample, in 1 / 2^32
	double phase = 0; // of pulses and noise
	uint32_t shift = 0x7FFF;
	float level = 1; // of noise
};

class Song
{
public:
	struct Data
	{
		Bytes code, bank, waves[4]; // files SSEQ or SSAR, SBNK and SWAR
		int start, base, volume, important = 0; // as in src/rom/sdat.lua, the last is `channels` there
	};
	explicit Song(const Data &data);
	// The next n samples, left and right in turns. Silence once it has ended.
	void render(int16_t *out, int n);
	bool done() const { return finished; }
	int voices() const { return (int) sounding.size(); }
	uint32_t seed = 1; // of notes at random

private:
	void update();
	void tick();
	void command(Track &t);
	std::shared_ptr<Voice> note(Track &t, int key, int velocity, int length);
	int channel(Kind kind, int priority) const;
	bool shape(Voice &v);
	void follow(Voice &v) const;
	void releaseAll(const Track &t);
	bool instrument(int program, int key, Instrument &out);
	bool definition(size_t at, int kind, Instrument &out);
	double random(double low, double high);

	static const int PIECE = 256;
	Data data;
	int master = 127, volume;
	double tempo = 120, count = 240, left = 0;
	bool yes = false, over = false, finished = false;
	std::vector<std::unique_ptr<Track>> tracks;
	std::vector<std::shared_ptr<Voice>> sounding;
	std::shared_ptr<Voice> channels[16];
	std::map<int, double> vars;
	std::map<int, std::unique_ptr<Wave>> known;
	float mixL[PIECE], mixR[PIECE];
};

} // namespace synth
