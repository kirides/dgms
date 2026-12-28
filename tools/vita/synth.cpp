#include "synth.h"
#include "simd.h"
#include <math.h>
#include <string.h>
#include <algorithm>

namespace synth
{

static const int SILENT = -723, PULSE_TIMER = 8006;
static const double UNIT = 16756991, CLOCK = 33513982 / 64.0 / 2728, LOOKS = 0.0001, EACH = 0.000011;
static const float LOUDNESS = 0.8f, KNEE = 0.75f;
static const double FASTEST = 32767, HIGHEST = 1024; // as in synth.lua: broken files would keep it busy for ever

// Loudness in tenths of a decibel, attack rates, and the tables of IMA ADPCM
static struct Tables
{
	int level[128], change[89][16]; // by a nibble of IMA ADPCM at each of its 89 steps
	uint8_t next[89][16]; // the step that follows
	float gain[724];
	int weight[724], wave[128], step[768]; // as WEIGHT, WAVE and STEP there
	Tables()
	{
		level[0] = SILENT;
		for (int i = 1; i < 128; i++)
			level[i] = std::max(SILENT, (int) floor(400 * log10(i / 127.0) + 0.5));
		for (int i = 0; i < 723; i++)
		{
			const int shift = i > 240 ? 16 : i > 120 ? 4 : i > 60 ? 2 : 1;
			int v = (int) floor(128 * shift * pow(10.0, -i / 200.0) + 0.5);
			if (v >= 127)
				v = i == 0 || shift == 16 ? 127 : 126;
			weight[i] = v * 16 / shift;
			gain[i] = (v == 127 ? 128 : v) / 128.0f / shift * LOUDNESS;
		}
		weight[723] = 0;
		gain[723] = 0;
		for (int i = 0; i < 128; i++)
		{
			const int v = (int) floor(127 * sin(i % 64 * 3.14159265358979323846 / 64) + 0.5);
			wave[i] = i < 64 ? v : -v;
		}
		for (int i = 0; i < 768; i++)
			step[i] = (int) floor(65536 * pow(2.0, i / 768.0) + 0.5);
		static const int sizes[] = {7, 8, 9, 10, 11, 12, 13, 14, 16, 17, 19, 21, 23, 25, 28, 31, 34, 37, 41, 45, 50, 55, 60, 66, 73, 80, 88, 97, 107,
			118, 130, 143, 157, 173, 190, 209, 230, 253, 279, 307, 337, 371, 408, 449, 494, 544, 598, 658, 724, 796, 876, 963, 1060, 1166, 1282, 1411,
			1552, 1707, 1878, 2066, 2272, 2499, 2749, 3024, 3327, 3660, 4026, 4428, 4871, 5358, 5894, 6484, 7132, 7845, 8630, 9493, 10442, 11487,
			12635, 13899, 15289, 16818, 18500, 20350, 22385, 24623, 27086, 29794, 32767};
		static_assert(sizeof(sizes) == 89 * sizeof(int), "89 steps");
		static const int8_t index[] = {-1, -1, -1, -1, 2, 4, 6, 8};
		for (int k = 0; k < 89; k++)
			for (int b = 0; b < 16; b++)
			{
				const int step = sizes[k], diff = (step >> 3) + (b & 1 ? step >> 2 : 0) + (b & 2 ? step >> 1 : 0) + (b & 4 ? step : 0);
				change[k][b] = b & 8 ? -diff : diff;
				next[k][b] = (uint8_t) std::max(0, std::min(88, k + index[b & 7]));
			}
	}
} T;

static int clamp(int v, int low, int high) { return std::max(low, std::min(high, v)); }
static int level(int v) { return T.level[clamp(v, 0, 127)]; }

static int attackRate(int v)
{
	static const uint8_t quick[] = {0, 1, 5, 14, 26, 38, 51, 63, 73, 84, 92, 100, 109, 116, 123, 127, 132, 137, 143};
	return v >= 109 && v <= 127 ? quick[127 - v] : 255 - v;
}

static int fallRate(int v)
{
	if (v == 127)
		return 0xFFFF;
	if (v == 126)
		return 0x3C00;
	return v < 50 ? v * 2 + 1 : (int) floor((double) 0x1E00 / (126 - v));
}

// Many loud instruments at once are pressed together above KNEE, as in src/sound.lua.
static int16_t soft(float x)
{
	float a = fabsf(x);
	if (a > KNEE)
	{
		a = (a - KNEE) / (1 - KNEE);
		a = KNEE + (1 - KNEE) * a / (1 + a);
		x = x < 0 ? -a : a;
	}
	return (int16_t) (x * 32767.0f);
}

// Samples ----------------------------------------------------------------------------------------------------------------------------------------

static Wave *decode(const Bytes &r, size_t p)
{
	int format = r.u8(p), first = r.u16(p + 6), perWord = format == 0 ? 4 : format == 1 ? 2 : 8;
	bool loops = r.u8(p + 1) != 0;
	size_t d = p + 12, words = std::min<size_t>(first + (size_t) r.u32(p + 8), (r.size > d ? r.size - d : 0) / 4);
	Wave *w = new Wave;
	w->timer = r.u16(p + 4) ? r.u16(p + 4) : (int) (UNIT / std::max(1, r.u16(p + 2)));
	w->lead = format == 2 ? 11 : 3;
	std::vector<int16_t> &s = w->samples;
	if (format == 0)
	{
		s.reserve(words * 4 + 1);
		for (size_t i = 0; i < words * 4; i++)
			s.push_back((int16_t) ((int8_t) r.data[d + i] * 256));
	}
	else if (format == 1)
	{
		s.reserve(words * 2 + 1);
		for (size_t i = 0; i < words * 2; i++)
			s.push_back((int16_t) r.s16(d + 2 * i));
	}
	else
	{
		const size_t bytes = words ? words * 4 - 4 : 0; // the first word is where it begins
		s.reserve(bytes * 2 + 1);
		s.resize(bytes * 2);
		int v = r.s16(d), k = std::min(88, r.u16(d + 2));
		int16_t *to = s.data();
		const uint8_t *from = r.data + d + 4;
		for (size_t i = 0; i < bytes; i++)
			for (int b = from[i], half = 0; half < 2; half++, b >>= 4)
			{
				v += T.change[k][b & 15];
				v = b & 8 ? std::max(-32767, v) : std::min(32767, v);
				k = T.next[k][b & 15];
				*to++ = (int16_t) v;
			}
		first--; // the header counts as a word of the loop start
	}
	w->count = (int) s.size();
	if (loops)
		w->loop = std::max(0, first * perWord);
	s.push_back(w->loop >= 0 && w->loop < w->count ? s[w->loop] : 0);
	return w;
}

bool Song::definition(size_t p, int kind, Instrument &d)
{
	const Bytes &r = data.bank;
	if (kind == 0 || kind >= 5)
		return false;
	d.base = r.u8(p + 4);
	d.attack = r.u8(p + 5);
	d.decay = r.u8(p + 6);
	d.sustain = r.u8(p + 7);
	d.release = r.u8(p + 8);
	d.pan = r.u8(p + 9);
	d.duty = r.u16(p) & 7;
	d.wave = nullptr;
	d.kind = kind == 2 ? PULSE : kind == 3 ? NOISE : SAMPLE;
	if (d.kind != SAMPLE)
		return true;
	int number = r.u16(p), archive = r.u16(p + 2);
	if (archive > 3 || !data.waves[archive].data || (uint32_t) number >= data.waves[archive].u32(0x38))
		return false;
	std::unique_ptr<Wave> &w = known[archive << 16 | number];
	if (!w)
		w.reset(decode(data.waves[archive], data.waves[archive].u32(0x3C + 4 * number)));
	d.wave = w.get();
	return true;
}

bool Song::instrument(int program, int key, Instrument &d)
{
	const Bytes &r = data.bank;
	if ((uint32_t) program >= r.u32(0x38))
		return false;
	size_t e = 0x3C + 4 * program, p = r.u16(e + 1) + 65536 * r.u8(e + 3);
	int kind = r.u8(e);
	if (kind == 16) // one definition per key
	{
		int low = r.u8(p), high = r.u8(p + 1);
		if (key < low || key > high)
			return false;
		p += 2 + 12 * (key - low);
	}
	else if (kind == 17) // up to eight ranges of keys
	{
		int i = 0;
		while (i < 8 && key > r.u8(p + i))
			i++;
		if (i == 8)
			return false;
		p += 8 + 12 * i;
	}
	else
		return definition(p, kind, d);
	return definition(p + 2, r.u16(p), d);
}

// The sequencer ----------------------------------------------------------------------------------------------------------------------------------

Song::Song(const Data &d) : data(d), volume(d.volume > 0 ? (int) floor(200 * log10(d.volume / 127.0) + 0.5) : SILENT)
{
	tracks.emplace_back(new Track);
	tracks[0]->pc = d.start;
}

double Song::random(double low, double high)
{
	seed = seed * 1103515245u + 12345u;
	return low + floor((seed >> 16 & 0x7FFF) / 32768.0 * (high - low + 1));
}

// A channel for a new note: a free one, else that of the least important note, among equals the quietest. -1: all others are more important.
int Song::channel(Kind kind, int priority) const
{
	static const int8_t sample[] = {4, 5, 6, 7, 2, 0, 3, 1, 8, 9, 10, 11, 14, 12, 15, 13}, pulse[] = {8, 9, 10, 11, 12, 13}, noise[] = {14, 15};
	const int8_t *list = kind == SAMPLE ? sample : kind == PULSE ? pulse : noise;
	int n = kind == SAMPLE ? 16 : kind == PULSE ? 6 : 2, best = -1, least = 0;
	int quietest = 0;
	for (int i = 0; i < n; i++)
	{
		const Voice *v = channels[list[i]].get();
		if (!v || v->done)
			return list[i];
		int p = v->stage == RELEASE ? 1 : v->priority;
		if (best < 0 || p < least || (p == least && v->loud < quietest))
		{
			best = list[i];
			least = p;
			quietest = v->loud;
		}
	}
	return priority < least ? -1 : best;
}

// What a note takes over from its track. One that fades away no longer does.
void Song::follow(Voice &v) const
{
	const Track &t = *v.track;
	v.bend = (int) floor(t.bend * t.range / 2.0);
	v.pan = t.pan;
	v.volume = level(t.volume) + level(t.expression) + level(master);
	v.modType = t.modType;
	v.modDepth = t.modDepth;
	v.modRange = t.modRange;
	v.modSpeed = t.modSpeed;
	v.modDelay = t.modDelay;
}

// All notes of a track fade away now, whatever length they had
void Song::releaseAll(const Track &t)
{
	for (auto &v : sounding)
		if (v->track == &t && v->stage != RELEASE)
		{
			follow(*v);
			v->timed = false;
			v->stage = RELEASE;
		}
}

std::shared_ptr<Voice> Song::note(Track &t, int key, int velocity, int length)
{
	key = clamp(key + t.transpose, 0, 127);
	std::shared_ptr<Voice> v = t.tie ? t.tied : nullptr;
	if (v && !v->done)
		v->key = key;
	else
	{
		Instrument d;
		const int priority = std::min(255, data.important + t.priority);
		int c = instrument(t.program, key, d) ? channel(d.kind, priority) : -1;
		if (c < 0)
		{
			t.portaKey = key;
			return nullptr;
		}
		if (channels[c] && !channels[c]->done)
		{
			channels[c]->done = true;
			sounding.erase(std::find(sounding.begin(), sounding.end(), channels[c]));
		}
		v = std::make_shared<Voice>();
		v->track = &t;
		v->def = d;
		v->key = key;
		v->priority = priority;
		v->channel = c;
		v->lead = d.wave ? d.wave->lead : 0;
		v->attack = attackRate(d.attack);
		v->decay = fallRate(d.decay);
		v->sustain = level(d.sustain) * 128;
		v->release = fallRate(d.release == 255 ? 0 : d.release);
		sounding.push_back(v);
		channels[c] = v;
	}
	if (t.attack >= 0)
		v->attack = attackRate(t.attack);
	if (t.decay >= 0)
		v->decay = fallRate(t.decay);
	if (t.sustain >= 0)
		v->sustain = level(t.sustain) * 128;
	if (t.release >= 0)
		v->release = fallRate(t.release);
	v->velocity = level(velocity);
	// An instrument with the release 255, usually a drum, does not care when its note ends: the sample rings out.
	v->timed = !t.tie && length > 0 && v->def.release != 255;
	v->length = length;
	v->sweep = t.sweep + (t.porta ? (t.portaKey - key) * 64 : 0);
	v->swept = 0;
	v->sweepBySong = t.portaTime == 0;
	v->sweepLength = v->sweepBySong ? length : (int) floor((double) t.portaTime * t.portaTime * abs(v->sweep) / 2048);
	t.portaKey = key;
	t.tied = v;
	return v;
}

// One command. Prefixes give the last argument another way: 0xA0 at random, 0xA1 from a variable.
void Song::command(Track &t)
{
	const Bytes &r = data.code;
	auto u8 = [&]() { return r.u8(t.pc++, 0xFF); };
	auto u16 = [&]() { int a = u8(); return a | u8() << 8; };
	auto s16 = [&]() { return (int) (int16_t) u16(); };
	auto u24 = [&]() { int a = u16(); return a | u8() << 16; };
	int c = u8();
	bool skip = false, isGiven = false;
	double given = 0;
	if (c == 0xA2)
	{
		skip = !yes;
		c = u8();
	}
	if (c == 0xA0 || c == 0xA1)
	{
		int how = c;
		c = u8();
		if (c < 0x80 || (c >= 0xB0 && c <= 0xBD))
			t.first = u8();
		if (how == 0xA0)
		{
			int a = s16(), b = s16();
			given = random(std::min(a, b), std::max(a, b));
		}
		else
		{
			auto found = vars.find(u8());
			given = found == vars.end() ? 0 : found->second;
		}
		isGiven = true;
	}
	auto lead = [&]() { return isGiven ? t.first : u8(); };
	auto byte = [&]() { return isGiven ? (int) (int64_t) given & 0xFF : u8(); };
	auto word = [&]() { return isGiven ? given : (double) s16(); };
	auto length = [&]() -> int {
		if (isGiven)
			return (int) given;
		uint32_t n = 0;
		int b;
		do
		{
			b = u8();
			n = n * 128 + (b & 127);
		} while (b >= 128 && (size_t) t.pc < r.size);
		return (int) n;
	};

	if (c < 0x80)
	{
		int velocity = lead(), n = length();
		if (skip)
			return;
		std::shared_ptr<Voice> v = note(t, c, std::min(127, velocity), std::max(0, n));
		if (t.noteWait)
		{
			t.wait = n;
			if (n == 0)
				t.waitFor = v;
		}
	}
	else if (c == 0x80)
	{
		int n = length();
		if (!skip)
			t.wait = n;
	}
	else if (c == 0x81)
	{
		int n = length();
		if (!skip)
			t.program = n & 0x7FFF;
	}
	else if (c == 0x93)
	{
		u8();
		int to = u24();
		if (!skip && tracks.size() < 16)
		{
			tracks.emplace_back(new Track);
			tracks.back()->pc = data.base + to;
		}
	}
	else if (c == 0x94 || c == 0x95)
	{
		int to = u24();
		if (skip)
			return;
		if (c == 0x95)
			t.stack.push_back(t.pc);
		t.pc = data.base + to;
	}
	else if (c >= 0xB0 && c <= 0xBD)
	{
		int i = lead();
		double n = word();
		if (skip)
			return;
		auto found = vars.find(i);
		double v = found == vars.end() ? -1 : found->second;
		switch (c)
		{
		case 0xB0: v = n; break;
		case 0xB1: v += n; break;
		case 0xB2: v -= n; break;
		case 0xB3: v *= n; break;
		case 0xB4: v = n != 0 ? trunc(v / n) : v; break;
		case 0xB5: v = n >= 0 ? v * pow(2.0, n) : floor(v / pow(2.0, -n)); break;
		case 0xB6: v = n < 0 ? -random(0, -n) : random(0, n); break;
		case 0xB8: yes = v == n; break;
		case 0xB9: yes = v >= n; break;
		case 0xBA: yes = v > n; break;
		case 0xBB: yes = v <= n; break;
		case 0xBC: yes = v < n; break;
		case 0xBD: yes = v != n; break;
		}
		vars[i] = v;
	}
	else if (c >= 0xC0 && c <= 0xD6)
	{
		int v = byte(), most = std::min(127, v);
		if (skip)
			return;
		switch (c)
		{
		case 0xC0: t.pan = v - 64; break;
		case 0xC1: t.volume = most; break;
		case 0xC2: master = most; break;
		case 0xC3: t.transpose = (int8_t) v; break;
		case 0xC4: t.bend = (int8_t) v; break;
		case 0xC5: t.range = v; break;
		case 0xC6: t.priority = v; break;
		case 0xC7: t.noteWait = v != 0; break;
		case 0xC8:
			t.tie = v != 0;
			releaseAll(t);
			t.tied.reset();
			break;
		case 0xC9: t.portaKey = v + t.transpose; t.porta = true; break;
		case 0xCA: t.modDepth = v; break;
		case 0xCB: t.modSpeed = v; break;
		case 0xCC: t.modType = v; break;
		case 0xCD: t.modRange = v; break;
		case 0xCE: t.porta = v != 0; break;
		case 0xCF: t.portaTime = v; break;
		case 0xD0: t.attack = most; break;
		case 0xD1: t.decay = most; break;
		case 0xD2: t.sustain = most; break;
		case 0xD3: t.release = most; break;
		case 0xD4: t.loops.push_back({t.pc, v}); break;
		case 0xD5: t.expression = most; break;
		}
	}
	else if (c == 0xE0 || c == 0xE1 || c == 0xE3)
	{
		double v = word();
		if (skip)
			return;
		if (c == 0xE0)
			t.modDelay = (int) v;
		else if (c == 0xE1)
			tempo = std::min(FASTEST, v);
		else
			t.sweep = (int) v;
	}
	else if (c == 0xFE)
		u16(); // how many tracks there will be
	else if (skip)
		return;
	else if (c == 0xFC)
	{
		if (t.loops.empty())
			return;
		Track::Loop &l = t.loops.back();
		if (l.left != 0 && --l.left == 0)
			t.loops.pop_back();
		else
			t.pc = l.pc;
	}
	else if (c == 0xFD)
	{
		if (t.stack.empty())
			return;
		t.pc = t.stack.back();
		t.stack.pop_back();
	}
	else
		t.ended = true;
}

void Song::tick()
{
	for (auto &v : sounding)
	{
		if (v->timed)
			v->length--;
		if (v->sweepBySong && v->swept < v->sweepLength)
			v->swept++;
	}
	bool playing = false;
	for (size_t i = 0; i < tracks.size(); i++) // the list can grow meanwhile
	{
		Track &t = *tracks[i];
		if (t.waitFor && t.waitFor->done)
			t.waitFor.reset();
		if (!t.ended && !t.waitFor)
		{
			if (t.wait > 0)
				t.wait--;
			for (int steps = 1; t.wait <= 0 && !t.waitFor && !t.ended; steps++)
			{
				command(t);
				if (steps > 2000)
					t.ended = true;
			}
			if (t.ended)
				releaseAll(t);
		}
		playing = playing || !t.ended;
	}
	over = !playing;
}

// Envelope, vibrato and pitch of a voice, 192 times a second. false: it is silent now.
bool Song::shape(Voice &v)
{
	if (v.stage == ATTACK)
	{
		v.amp = -(-v.amp * v.attack / 256);
		if (v.amp >= 0)
		{
			v.amp = 0;
			v.stage = DECAY;
		}
	}
	else if (v.stage == DECAY)
	{
		v.amp -= v.decay;
		if (v.amp <= v.sustain)
		{
			v.amp = v.sustain;
			v.stage = SUSTAIN;
		}
	}
	else if (v.stage == RELEASE)
	{
		v.amp -= v.release;
	}
	int pitch = (v.key - v.def.base) * 64 + v.bend;
	if (v.sweep != 0 && v.swept < v.sweepLength)
	{
		pitch += (int) ((int64_t) v.sweep * (v.sweepLength - v.swept) / v.sweepLength);
		if (!v.sweepBySong)
			v.swept++;
	}
	int loud = (int) floor(v.amp / 128.0) + v.velocity + v.volume + volume, pan = v.def.pan - 64 + v.pan;
	// The vibrato goes on where nobody hears it, so that one that comes in the middle of a note begins anywhere
	if (v.lfoWait < v.modDelay)
		v.lfoWait++;
	else
	{
		if (v.modDepth > 0)
		{
			const int wave = T.wave[v.lfo / 256] * v.modDepth * v.modRange;
			if (v.modType == 0)
				pitch += (int) floor(wave / 256.0);
			else if (v.modType == 1)
				loud += (int) floor(wave * 60 / 16384.0);
			else
				pan += (int) floor(wave / 256.0);
		}
		v.lfo = (v.lfo + 64 * v.modSpeed) % 32768;
	}
	if (loud <= SILENT && v.stage == RELEASE)
		return false;
	const int quiet = clamp(-loud, 0, -SILENT);
	const float g = T.gain[quiet];
	v.loud = T.weight[quiet];
	pan = clamp(pan + 64, 0, 127);
	const float p = (pan == 127 ? 128 : pan) / 128.0f;
	v.left = g * (1 - p);
	v.right = g * p;
	// the steps of an octave stand in a table of 16 bits
	const int octave = (int) floor(-pitch / 768.0);
	double timer = floor((double) (v.def.wave ? v.def.wave->timer : PULSE_TIMER) * T.step[-pitch - 768 * octave] * pow(2.0, octave - 16));
	timer = std::max(16.0, std::min(65535.0, timer));
	if (v.def.kind == PULSE)
		timer -= (int) timer % 4;
	v.step = std::min(HIGHEST, UNIT / timer / RATE);
	return true;
}

// Mixing -----------------------------------------------------------------------------------------------------------------------------------------

// In runs in which the wave neither ends nor starts over, so that the inner loop has nothing to ask
static void sample(Voice &v, float *__restrict L, float *__restrict R, int n)
{
	const Wave &w = *v.def.wave;
	const int16_t *s = w.samples.data();
	if (v.ended)
		return;
	int i = 0;
	if (v.lead > 0)
	{
		i = std::min(n, (int) ceil(v.lead / v.step));
		v.lead -= i * v.step;
		if (v.lead < 0)
		{
			v.place = (int) -v.lead;
			v.part = (uint32_t) ((-v.lead - v.place) * 4294967296.0);
			v.lead = 0;
		}
	}
	const int whole = (int) v.step;
	const uint32_t rest = (uint32_t) ((v.step - whole) * 4294967296.0);
	const uint64_t step = (uint64_t) whole << 32 | rest;
	const float l = v.left / 32768, r = v.right / 32768;
	int k = v.place;
	uint32_t part = v.part;
	while (i < n)
	{
		if (k >= w.count)
		{
			if (w.loop < 0 || w.loop >= w.count)
			{
				v.ended = true;
				break;
			}
			k = w.loop + (k - w.count) % (w.count - w.loop);
		}
		// as many as begin before the end; the last of the wave has a neighbour of its own behind it
		uint64_t room = ((uint64_t) (w.count - k) << 32) - part;
		int run = n - i;
		if (step * (uint64_t) run >= room) // step is below 2^40 or so, run below 2^9
			run = (int) ((room + step - 1) / step);
		run = std::min(run, n - i);
		const int e = i + run;
		i += simd::mix(s, k, part, whole, rest, l, r, L + i, R + i, run);
		for (; i < e; i++)
		{
			const int a = s[k];
			const float x = a + (s[k + 1] - a) * ((part >> 8) * (1.0f / 16777216));
			L[i] += x * l;
			R[i] += x * r;
			const uint32_t next = part + rest;
			k += whole + (next < part);
			part = next;
		}
	}
	v.place = k;
	v.part = part;
}

static void pulse(Voice &v, float *L, float *R, int n)
{
	double pos = v.phase, step = v.step / 8, high = v.def.duty == 7 ? 1 : 1 - (v.def.duty + 1) / 8.0;
	for (int i = 0; i < n; i++)
	{
		const float x = pos >= high ? 1 : -1;
		L[i] += x * v.left;
		R[i] += x * v.right;
		pos += step;
		pos -= (int) pos;
	}
	v.phase = pos;
}

static void noise(Voice &v, float *L, float *R, int n)
{
	double pos = v.phase;
	uint32_t x = v.shift;
	float y = v.level;
	for (int i = 0; i < n; i++)
	{
		L[i] += y * v.left;
		R[i] += y * v.right;
		for (pos += v.step; pos >= 1; pos--)
		{
			y = x & 1 ? -1 : 1;
			x = x & 1 ? x >> 1 ^ 0x6000 : x >> 1;
		}
	}
	v.phase = pos;
	v.shift = x;
	v.level = y;
}

void Song::update()
{
	while (count >= 240 && !over)
	{
		count -= 240;
		tick();
	}
	count += tempo;
	for (auto &v : sounding)
		if (v->stage != RELEASE)
		{
			follow(*v);
			if (v->timed && v->length <= 0)
			{
				v->timed = false;
				v->stage = RELEASE;
			}
		}
	for (size_t i = sounding.size(); i-- > 0;)
	{
		Voice &v = *sounding[i];
		// The console notices only at the second step after it that a sample is over; until then no note gets its channel
		const Wave *w = v.def.wave;
		const bool over = v.closing;
		v.closing = v.ended || (w && (w->loop < 0 || w->loop >= w->count) && v.lead == 0
			&& w->count - v.place - v.part / 4294967296.0 < (LOOKS + EACH * v.channel) * v.step * RATE);
		if (over || !shape(v))
		{
			v.done = true;
			sounding.erase(sounding.begin() + i);
		}
	}
	if (over)
	{
		for (auto &v : sounding)
			if (!v->timed)
				v->stage = RELEASE;
		finished = sounding.empty();
	}
}

void Song::render(int16_t *out, int n)
{
	while (n > 0 && !finished)
	{
		if (left < 1)
		{
			left += (double) RATE / CLOCK;
			update();
		}
		const int m = std::min(std::min(n, (int) left), (int) PIECE);
		memset(mixL, 0, m * sizeof(float));
		memset(mixR, 0, m * sizeof(float));
		for (auto &v : sounding)
			if (!v->done)
				(v->def.kind == SAMPLE ? sample : v->def.kind == PULSE ? pulse : noise)(*v, mixL, mixR, m);
		for (int i = 0; i < m;)
		{
			const int plain = simd::quiet(mixL + i, mixR + i, KNEE, out, m - i);
			out += 2 * plain, i += plain;
			for (const int e = std::min(m, i + simd::SOME); i < e; i++)
			{
				*out++ = soft(mixL[i]);
				*out++ = soft(mixR[i]);
			}
		}
		n -= m;
		left -= m;
	}
	memset(out, 0, n * 2 * sizeof(int16_t));
}

} // namespace synth

#ifdef SYNTH_LIBRARY // for tools/synth_compare.lua
#ifdef _WIN32
#define SHOWN extern "C" __declspec(dllexport)
#else
#define SHOWN extern "C" __attribute__((visibility("default")))
#endif
// files: SSEQ or SSAR, SBNK and four SWAR, nullptr for none
SHOWN synth::Song *synth_new(const uint8_t *const *files, const int *sizes, int start, int base, int volume, int important)
{
	synth::Song::Data d;
	synth::Bytes *all[] = {&d.code, &d.bank, &d.waves[0], &d.waves[1], &d.waves[2], &d.waves[3]};
	for (int i = 0; i < 6; i++)
	{
		all[i]->data = files[i];
		all[i]->size = sizes[i];
	}
	d.start = start;
	d.base = base;
	d.volume = volume;
	d.important = important;
	return new synth::Song(d);
}
SHOWN void synth_render(synth::Song *s, int16_t *out, int n) { s->render(out, n); }
SHOWN int synth_done(synth::Song *s) { return s->done(); }
SHOWN void synth_free(synth::Song *s) { delete s; }
#endif
