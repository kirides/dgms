// love.sound and love.audio: blocks of sound that the game mixes itself (src/sound.lua), handed to SDL one after the other
#include "love/api.h"
#include <SDL3/SDL.h>
#include <algorithm>
#include <cmath>

namespace dgms::love {
bool mute = false;
namespace {

struct Source : Thing {
	SDL_AudioStream *stream = nullptr;
	int rate, bits, channels, room; // room: so many blocks at most, 0: one piece
	bool playing = false, loops = false;
	std::vector<size_t> blocks;
	Ref<SoundData> all;
	double volume = 1;
	const char *type() const override { return "Source"; }
	int frame() const { return channels * bits / 8; }
	void open()
	{
		if (stream) return;
		if (!SDL_WasInit(SDL_INIT_AUDIO) && !SDL_InitSubSystem(SDL_INIT_AUDIO)) fail("no sound: %s", SDL_GetError());
#ifdef __vita__
		SDL_SetHint(SDL_HINT_AUDIO_DEVICE_SAMPLE_FRAMES, "1024"); // SDL would take pieces for 48000 a second and then ask for whole ones of 64
#endif
		SDL_AudioSpec s{bits == 8 ? SDL_AUDIO_U8 : SDL_AUDIO_S16, channels, rate};
		stream = SDL_OpenAudioDeviceStream(SDL_AUDIO_DEVICE_DEFAULT_PLAYBACK, &s, nullptr, nullptr);
		if (!stream) fail("no sound: %s", SDL_GetError());
		if (mute) SDL_SetAudioDeviceGain(SDL_GetAudioStreamDevice(stream), 0);
	}
	size_t left() const { return stream ? size_t(std::max(0, SDL_GetAudioStreamQueued(stream))) : 0; }
	int freeBlocks()
	{
		size_t n = left(), sum = 0, keep = 0;
		for (size_t i = blocks.size(); i-- > 0 && sum < n;) sum += blocks[i], keep++;
		blocks.erase(blocks.begin(), blocks.end() - long(keep));
		return room - int(blocks.size());
	}
	bool sounds() { return playing && (loops || left() > 0); }
	~Source() override { if (stream) SDL_DestroyAudioStream(stream); }
};
std::vector<Source *> live;

int newSoundData(lua_State *L) // samples, rate, bits, channels
{
	Ref<SoundData> d(new SoundData);
	size_t n = size_t(luaL_checknumber(L, 1));
	d->rate = int(number(L, 2, 44100));
	d->bits = int(number(L, 3, 16));
	d->channels = int(number(L, 4, 2));
	if ((d->bits != 8 && d->bits != 16) || d->channels < 1 || d->channels > 2) fail("Invalid bit depth or channel count");
	d->b.assign(n * size_t(d->channels * d->bits / 8), d->bits == 8 ? 128 : 0);
	return push(L, d.get()), 1;
}
SoundData *sound(lua_State *L) { return check<SoundData>(L, 1, "SoundData"); }
int sCount(lua_State *L) { return lua_pushnumber(L, double(sound(L)->samples())), 1; }
int sRate(lua_State *L) { return lua_pushinteger(L, sound(L)->rate), 1; }
int sBits(lua_State *L) { return lua_pushinteger(L, sound(L)->bits), 1; }
int sChannels(lua_State *L) { return lua_pushinteger(L, sound(L)->channels), 1; }
int sDuration(lua_State *L) { return lua_pushnumber(L, double(sound(L)->samples()) / sound(L)->rate), 1; }
int sGet(lua_State *L)
{
	SoundData *d = sound(L);
	size_t i = size_t(luaL_checknumber(L, 2));
	if (!lua_isnoneornil(L, 3)) i = i * size_t(d->channels) + size_t(luaL_checknumber(L, 3)) - 1;
	if (i >= d->samples() * size_t(d->channels)) fail("Attempt to get out-of-range sample!");
	if (d->bits == 8) return lua_pushnumber(L, (double(d->b[i]) - 128) / 127), 1;
	int16_t v;
	memcpy(&v, &d->b[i * 2], 2);
	return lua_pushnumber(L, v / 32767.0), 1;
}
int sSet(lua_State *L)
{
	SoundData *d = sound(L);
	bool c = !lua_isnoneornil(L, 4);
	size_t i = size_t(luaL_checknumber(L, 2));
	if (c) i = i * size_t(d->channels) + size_t(luaL_checknumber(L, 3)) - 1;
	if (i >= d->samples() * size_t(d->channels)) fail("Attempt to set out-of-range sample!");
	double x = luaL_checknumber(L, c ? 4 : 3);
	if (d->bits == 8) d->b[i] = uint8_t(x * 127 + 128);
	else {
		int16_t v = int16_t(x * 32767);
		memcpy(&d->b[i * 2], &v, 2);
	}
	return 0;
}

int newQueueableSource(lua_State *L) // rate, bits, channels, blocks
{
	Ref<Source> s(new Source);
	s->rate = integer(L, 1);
	s->bits = integer(L, 2);
	s->channels = integer(L, 3);
	s->room = int(number(L, 4, 8));
	s->open();
	return push(L, s.get()), 1;
}
int newSource(lua_State *L)
{
	auto *d = check<SoundData>(L, 1, "SoundData");
	Ref<Source> s(new Source);
	s->rate = d->rate;
	s->bits = d->bits;
	s->channels = d->channels;
	s->room = 0;
	s->all = Ref<SoundData>(d);
	return push(L, s.get()), 1;
}
Source *source(lua_State *L) { return check<Source>(L, 1, "Source"); }
int queue(lua_State *L)
{
	Source *s = source(L);
	auto *d = check<SoundData>(L, 2, "SoundData");
	if (d->rate != s->rate || d->channels != s->channels || d->bits != s->bits) fail("Queued sound data must have same format as sound Source.");
	if (s->freeBlocks() <= 0) return lua_pushboolean(L, 0), 1;
	SDL_PutAudioStreamData(s->stream, d->bytes(), int(d->size()));
	s->blocks.push_back(d->size());
	return lua_pushboolean(L, 1), 1;
}
int freeCount(lua_State *L) { return lua_pushinteger(L, source(L)->freeBlocks()), 1; }
int play(lua_State *L)
{
	Source *s = source(L);
	s->open();
	if (s->all && !s->sounds()) {
		SDL_ClearAudioStream(s->stream);
		SDL_PutAudioStreamData(s->stream, s->all->bytes(), int(s->all->size()));
		SDL_FlushAudioStream(s->stream);
	}
	s->playing = true;
	if (std::find(live.begin(), live.end(), s) == live.end()) live.push_back(s), s->refs++;
	return lua_pushboolean(L, SDL_ResumeAudioStreamDevice(s->stream)), 1;
}
int pause(lua_State *L)
{
	Source *s = source(L);
	if (s->stream) SDL_PauseAudioStreamDevice(s->stream);
	return s->playing = false, 0;
}
void silence(Source *s)
{
	if (s->stream) {
		SDL_PauseAudioStreamDevice(s->stream);
		SDL_ClearAudioStream(s->stream);
	}
	s->blocks.clear();
	s->playing = false;
}
int stop(lua_State *L) { return silence(source(L)), 0; }
int isPlaying(lua_State *L) { return lua_pushboolean(L, source(L)->sounds()), 1; }
int setVolume(lua_State *L)
{
	Source *s = source(L);
	s->volume = luaL_checknumber(L, 2);
	s->open();
	return SDL_SetAudioStreamGain(s->stream, float(s->volume)), 0;
}
int getVolume(lua_State *L) { return lua_pushnumber(L, source(L)->volume), 1; }
int setPitch(lua_State *L)
{
	source(L)->open();
	return SDL_SetAudioStreamFrequencyRatio(source(L)->stream, float(luaL_checknumber(L, 2))), 0;
}
void sweep() // those that are over
{
	for (size_t i = live.size(); i-- > 0;)
		if (!live[i]->sounds()) {
			Source *s = live[i];
			live.erase(live.begin() + long(i));
			if (--s->refs == 0) delete s;
		}
}
int active(lua_State *L) { return sweep(), lua_pushinteger(L, lua_Integer(live.size())), 1; }
int stopAll(lua_State *L)
{
	if (lua_gettop(L)) return stop(L);
	for (Source *s : live) silence(s);
	return sweep(), 0;
}
} // namespace

void closeAudio()
{
	for (Source *s : live) silence(s);
	sweep();
}

void openAudio(lua_State *L)
{
	static const luaL_Reg s[] = {{"newSoundData", safe<newSoundData>}, {nullptr, nullptr}};
	part(L, "sound", s);
	static const luaL_Reg d[] = {{"getSampleCount", safe<sCount>}, {"getSampleRate", safe<sRate>}, {"getBitDepth", safe<sBits>}, {"getChannelCount", safe<sChannels>}, {"getDuration", safe<sDuration>}, {"getSample", safe<sGet>}, {"setSample", safe<sSet>}, {nullptr, nullptr}};
	methods(L, "SoundData", d);
	static const luaL_Reg a[] = {{"newSource", safe<newSource>}, {"newQueueableSource", safe<newQueueableSource>}, {"getActiveSourceCount", safe<active>}, {"stop", safe<stopAll>}, {nullptr, nullptr}};
	part(L, "audio", a);
	static const luaL_Reg o[] = {{"queue", safe<queue>}, {"getFreeBufferCount", safe<freeCount>}, {"play", safe<play>}, {"pause", safe<pause>}, {"stop", safe<stop>}, {"isPlaying", safe<isPlaying>}, {"setVolume", safe<setVolume>}, {"getVolume", safe<getVolume>}, {"setPitch", safe<setPitch>}, {nullptr, nullptr}};
	methods(L, "Source", o);
}

} // namespace dgms::love
