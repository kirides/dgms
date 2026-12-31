// The window, the clock, buttons, random numbers: what LÖVE has in love.window, timer, math, event, keyboard, mouse, joystick and system
#include "love/graphics.h"
#include <SDL3/SDL.h>
#include <algorithm>
#include <array>
#include <cmath>
#include <deque>
#include <map>
#ifdef __vita__
#include "vita/vita.h"
#endif

namespace dgms {
extern double (*ownRandom)(double n);
extern lua_CFunction ownRandomLua;
}
namespace dgms::love {
void startGraphics(std::unique_ptr<rhi::Device> d);
void endPicture();
Screen screen;
bool restart = false;

namespace {
SDL_Window *window = nullptr;
SDL_GLContext context = nullptr;
Uint64 began = 0;

// ---- timer
double now() { return double(SDL_GetPerformanceCounter() - began) / double(SDL_GetPerformanceFrequency()); }
double last = 0, delta = 0;
int frames = 0, fps = 0;
double counted = 0;
int getTime(lua_State *L) { return lua_pushnumber(L, now()), 1; }
int step(lua_State *L)
{
	double t = now();
	delta = t - last;
	last = t;
	frames++;
	if (t - counted >= 1) {
		fps = int(double(frames) / (t - counted) + 0.5);
		counted = t;
		frames = 0;
	}
	return lua_pushnumber(L, delta), 1;
}
int getDelta(lua_State *L) { return lua_pushnumber(L, delta), 1; }
int getFPS(lua_State *L) { return lua_pushinteger(L, fps), 1; }
int sleep(lua_State *L)
{
	double s = luaL_checknumber(L, 1);
	if (s > 0) SDL_DelayPrecise(Uint64(s * 1e9));
	return 0;
}

// ---- math. The numbers come in the same order as those of LÖVE for the same seed
uint64_t dice = 0;
double roll()
{
	dice ^= dice >> 12;
	dice ^= dice << 25;
	dice ^= dice >> 27;
	uint64_t r = (dice * 2685821657736338717ull) >> 12 | uint64_t(0x3ff) << 52;
	double d;
	memcpy(&d, &r, 8);
	return d - 1;
}
void seed(uint64_t k)
{
	do {
		k = ~k + (k << 21);
		k ^= k >> 24;
		k = k + (k << 3) + (k << 8);
		k ^= k >> 14;
		k = k + (k << 2) + (k << 4);
		k ^= k >> 28;
		k += k << 31;
	} while (k == 0);
	dice = k;
}
double upTo(double n) { return std::floor(roll() * n) + 1; }
int random(lua_State *L)
{
	double r = roll();
	if (!lua_isnoneornil(L, 2)) {
		double l = luaL_checknumber(L, 1), u = luaL_checknumber(L, 2);
		return lua_pushnumber(L, std::floor(r * (u - l + 1)) + l), 1;
	}
	if (!lua_isnoneornil(L, 1)) return lua_pushnumber(L, std::floor(r * luaL_checknumber(L, 1)) + 1), 1;
	return lua_pushnumber(L, r), 1;
}
int setRandomSeed(lua_State *L)
{
	if (lua_isnoneornil(L, 2)) seed(uint64_t(luaL_checknumber(L, 1)));
	else seed(uint64_t(uint32_t(luaL_checknumber(L, 1))) | uint64_t(uint32_t(luaL_checknumber(L, 2))) << 32);
	return 0;
}
int getRandomState(lua_State *L)
{
	char t[24];
	snprintf(t, sizeof t, "0x%016llx", (unsigned long long) dice);
	return lua_pushstring(L, t), 1;
}
int setRandomState(lua_State *L)
{
	char *end;
	unsigned long long v = strtoull(luaL_checkstring(L, 1), &end, 16);
	if (*end || !v) return luaL_error(L, "this is no state of random numbers");
	dice = v;
	return 0;
}
int newTransform(lua_State *L)
{
	Ref<Transform> t(new Transform);
	t->m = matrixAt(L, 1);
	return push(L, t.get()), 1;
}
int tSet(lua_State *L) { return check<Transform>(L, 1, "Transform")->m = matrixAt(L, 2), lua_settop(L, 1), 1; }
int tReset(lua_State *L) { return check<Transform>(L, 1, "Transform")->m = Mat(), lua_settop(L, 1), 1; }
int tSetMatrix(lua_State *L) // row by row, 4 x 4
{
	Mat m;
	float v[16];
	bool table = lua_istable(L, 2);
	for (int i = 0; i < 16; i++) {
		if (table) lua_rawgeti(L, 2, i + 1);
		v[i] = float(luaL_checknumber(L, table ? -1 : i + 2));
		if (table) lua_pop(L, 1);
	}
	m = {v[0], v[4], v[1], v[5], v[3], v[7]};
	return check<Transform>(L, 1, "Transform")->m = m, lua_settop(L, 1), 1;
}
int triangulate(lua_State *L) // cuts ears
{
	std::vector<std::array<double, 2>> p;
	bool table = lua_istable(L, 1);
	int n = table ? int(lua_objlen(L, 1)) : lua_gettop(L);
	for (int i = 0; i + 1 < n; i += 2) {
		if (table) lua_rawgeti(L, 1, i + 1), lua_rawgeti(L, 1, i + 2);
		else lua_pushvalue(L, i + 1), lua_pushvalue(L, i + 2);
		p.push_back({luaL_checknumber(L, -2), luaL_checknumber(L, -1)});
		lua_pop(L, 2);
	}
	if (p.size() < 3) fail("Not a polygon");
	auto side = [](auto &a, auto &b, auto &c) { return (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0]); };
	double area = 0;
	for (size_t i = 0; i < p.size(); i++) {
		auto &a = p[i], &b = p[(i + 1) % p.size()];
		area += a[0] * b[1] - a[1] * b[0];
	}
	if (area < 0) std::reverse(p.begin(), p.end());
	lua_newtable(L);
	int out = 0;
	auto cut = [&](auto &a, auto &b, auto &c) {
		lua_createtable(L, 6, 0);
		int k = 0;
		for (double v : {a[0], a[1], b[0], b[1], c[0], c[1]}) {
			lua_pushnumber(L, v);
			lua_rawseti(L, -2, ++k);
		}
		lua_rawseti(L, -2, ++out);
	};
	while (p.size() > 3) {
		bool found = false;
		for (size_t i = 0; i < p.size() && !found; i++) {
			auto &a = p[(i + p.size() - 1) % p.size()], &b = p[i], &c = p[(i + 1) % p.size()];
			if (side(a, b, c) < 0) continue;
			bool ear = true;
			for (auto &q : p)
				if (q != a && q != b && q != c && side(a, b, q) >= 0 && side(b, c, q) >= 0 && side(c, a, q) >= 0) ear = false;
			if (!ear) continue;
			cut(a, b, c);
			p.erase(p.begin() + long(i));
			found = true;
		}
		if (!found) fail("Cannot triangulate polygon.");
	}
	cut(p[0], p[1], p[2]);
	return 1;
}

// ---- events
struct Event {
	const char *name;
	std::vector<std::pair<int, std::string>> args; // 's' text, 'n' number, 'b' yes or no, 't' an id
	std::vector<double> numbers;
	Ref<Thing> thing;
};
std::deque<Event> waiting;

struct Name {
	SDL_Scancode code;
	const char *name;
};
const Name NAMES[] = {{SDL_SCANCODE_RETURN, "return"}, {SDL_SCANCODE_ESCAPE, "escape"}, {SDL_SCANCODE_BACKSPACE, "backspace"}, {SDL_SCANCODE_TAB, "tab"}, {SDL_SCANCODE_SPACE, "space"}, {SDL_SCANCODE_MINUS, "-"}, {SDL_SCANCODE_EQUALS, "="}, {SDL_SCANCODE_LEFTBRACKET, "["}, {SDL_SCANCODE_RIGHTBRACKET, "]"}, {SDL_SCANCODE_BACKSLASH, "\\"}, {SDL_SCANCODE_NONUSHASH, "nonus#"}, {SDL_SCANCODE_SEMICOLON, ";"}, {SDL_SCANCODE_APOSTROPHE, "'"}, {SDL_SCANCODE_GRAVE, "`"}, {SDL_SCANCODE_COMMA, ","}, {SDL_SCANCODE_PERIOD, "."}, {SDL_SCANCODE_SLASH, "/"}, {SDL_SCANCODE_CAPSLOCK, "capslock"}, {SDL_SCANCODE_PRINTSCREEN, "printscreen"}, {SDL_SCANCODE_SCROLLLOCK, "scrolllock"}, {SDL_SCANCODE_PAUSE, "pause"}, {SDL_SCANCODE_INSERT, "insert"}, {SDL_SCANCODE_HOME, "home"}, {SDL_SCANCODE_PAGEUP, "pageup"}, {SDL_SCANCODE_DELETE, "delete"}, {SDL_SCANCODE_END, "end"}, {SDL_SCANCODE_PAGEDOWN, "pagedown"}, {SDL_SCANCODE_RIGHT, "right"}, {SDL_SCANCODE_LEFT, "left"}, {SDL_SCANCODE_DOWN, "down"}, {SDL_SCANCODE_UP, "up"}, {SDL_SCANCODE_NUMLOCKCLEAR, "numlock"}, {SDL_SCANCODE_KP_DIVIDE, "kp/"}, {SDL_SCANCODE_KP_MULTIPLY, "kp*"}, {SDL_SCANCODE_KP_MINUS, "kp-"}, {SDL_SCANCODE_KP_PLUS, "kp+"}, {SDL_SCANCODE_KP_ENTER, "kpenter"}, {SDL_SCANCODE_KP_PERIOD, "kp."}, {SDL_SCANCODE_KP_0, "kp0"}, {SDL_SCANCODE_NONUSBACKSLASH, "nonusbackslash"}, {SDL_SCANCODE_APPLICATION, "application"}, {SDL_SCANCODE_LCTRL, "lctrl"}, {SDL_SCANCODE_LSHIFT, "lshift"}, {SDL_SCANCODE_LALT, "lalt"}, {SDL_SCANCODE_LGUI, "lgui"}, {SDL_SCANCODE_RCTRL, "rctrl"}, {SDL_SCANCODE_RSHIFT, "rshift"}, {SDL_SCANCODE_RALT, "ralt"}, {SDL_SCANCODE_RGUI, "rgui"}, {SDL_SCANCODE_AC_BACK, "acback"}};
const std::string &nameOf(SDL_Scancode c)
{
	static const std::map<int, std::string> all = [] {
		std::map<int, std::string> m;
		for (auto &n : NAMES) m[n.code] = n.name;
		for (int i = 0; i < 26; i++) m[SDL_SCANCODE_A + i] = std::string(1, char('a' + i));
		for (int i = 1; i <= 10; i++) {
			m[SDL_SCANCODE_1 + i - 1] = std::to_string(i % 10);
			if (i < 10) m[SDL_SCANCODE_KP_1 + i - 1] = "kp" + std::to_string(i);
		}
		for (int i = 1; i <= 12; i++) m[SDL_SCANCODE_F1 + i - 1] = "f" + std::to_string(i);
		return m;
	}();
	static const std::string unknown = "unknown";
	auto it = all.find(c);
	return it == all.end() ? unknown : it->second;
}
SDL_Scancode codeOf(const std::string &n)
{
	for (int i = 0; i < SDL_SCANCODE_COUNT; i++)
		if (nameOf(SDL_Scancode(i)) == n) return SDL_Scancode(i);
	fail("Invalid scancode: %s", n.c_str());
}
std::string keyOf(SDL_Scancode c)
{
	SDL_Keycode k = SDL_GetKeyFromScancode(c, SDL_KMOD_NONE, false);
	if (k > 32 && k < 127) return std::string(1, char(k));
	if (k >= 128 && k < 0x40000000) return SDL_GetKeyName(k);
	return nameOf(c);
}

struct Pad : Thing {
	SDL_Gamepad *pad = nullptr;
	SDL_JoystickID id = 0;
	const char *type() const override { return "Joystick"; }
};
std::map<SDL_JoystickID, Ref<Pad>> pads;
bool repeats = false;
const char *const BUTTONS[] = {"a", "b", "x", "y", "back", "guide", "start", "leftstick", "rightstick", "leftshoulder", "rightshoulder", "dpup", "dpdown", "dpleft", "dpright", "misc1", "paddle1", "paddle2", "paddle3", "paddle4", "touchpad"};
const char *const AXES[] = {"leftx", "lefty", "rightx", "righty", "triggerleft", "triggerright"};
float units(float px) { return px; } // SDL counts the mouse in units of the window already

struct FileThing;
Event make(const char *name) { return {name, {}, {}, {}}; }
Event &with(Event &e, const std::string &s) { return e.args.push_back({'s', s}), e; }
Event &with(Event &e, double v) { return e.args.push_back({'n', ""}), e.numbers.push_back(v), e; }
Event &with(Event &e, bool v) { return e.args.push_back({'b', ""}), e.numbers.push_back(v), e; }
void measure()
{
	SDL_GetWindowSizeInPixels(window, &screen.w, &screen.h);
	int w, h;
	SDL_GetWindowSize(window, &w, &h);
	screen.scale = w > 0 ? float(screen.w) / float(w) : 1;
	device().resized(screen.w, screen.h);
}
int pump(lua_State *)
{
	SDL_Event e;
	while (SDL_PollEvent(&e)) {
		Event o = make("");
		switch (e.type) {
		case SDL_EVENT_QUIT: o.name = "quit"; break;
		case SDL_EVENT_KEY_DOWN:
			if (e.key.repeat && !repeats) continue;
			o.name = "keypressed";
			with(with(with(o, keyOf(e.key.scancode)), nameOf(e.key.scancode)), bool(e.key.repeat));
			break;
		case SDL_EVENT_KEY_UP:
			o.name = "keyreleased";
			with(with(o, keyOf(e.key.scancode)), nameOf(e.key.scancode));
			break;
		case SDL_EVENT_TEXT_INPUT: o.name = "textinput"; with(o, std::string(e.text.text)); break;
		case SDL_EVENT_MOUSE_MOTION:
			o.name = "mousemoved";
			for (float v : {e.motion.x, e.motion.y, e.motion.xrel, e.motion.yrel}) with(o, double(units(v)));
			with(o, e.motion.which == SDL_TOUCH_MOUSEID);
			break;
		case SDL_EVENT_MOUSE_BUTTON_DOWN: case SDL_EVENT_MOUSE_BUTTON_UP: {
			o.name = e.type == SDL_EVENT_MOUSE_BUTTON_DOWN ? "mousepressed" : "mousereleased";
			int b = e.button.button == SDL_BUTTON_RIGHT ? 2 : e.button.button == SDL_BUTTON_MIDDLE ? 3 : e.button.button;
			with(with(with(o, double(units(e.button.x))), double(units(e.button.y))), double(b));
			with(with(o, e.button.which == SDL_TOUCH_MOUSEID), double(e.button.clicks));
			break;
		}
		case SDL_EVENT_MOUSE_WHEEL: o.name = "wheelmoved"; with(with(o, double(e.wheel.x)), double(e.wheel.y)); break;
		case SDL_EVENT_FINGER_DOWN: case SDL_EVENT_FINGER_MOTION: case SDL_EVENT_FINGER_UP: {
			o.name = e.type == SDL_EVENT_FINGER_DOWN ? "touchpressed" : e.type == SDL_EVENT_FINGER_UP ? "touchreleased" : "touchmoved";
			float w = float(screen.w) / screen.scale, h = float(screen.h) / screen.scale;
			o.args.push_back({'t', ""});
			o.numbers.push_back(double(e.tfinger.fingerID));
			for (float v : {e.tfinger.x * w, e.tfinger.y * h, e.tfinger.dx * w, e.tfinger.dy * h, e.tfinger.pressure}) with(o, double(v));
			break;
		}
		case SDL_EVENT_WINDOW_PIXEL_SIZE_CHANGED:
			measure();
			o.name = "resize";
			with(with(o, double(screen.w) / double(screen.scale)), double(screen.h) / double(screen.scale));
			break;
		case SDL_EVENT_WINDOW_FOCUS_GAINED: case SDL_EVENT_WINDOW_FOCUS_LOST: o.name = "focus"; with(o, e.type == SDL_EVENT_WINDOW_FOCUS_GAINED); break;
		case SDL_EVENT_WINDOW_MINIMIZED: case SDL_EVENT_WINDOW_HIDDEN: o.name = "visible"; with(o, false); break;
		case SDL_EVENT_WINDOW_RESTORED: case SDL_EVENT_WINDOW_SHOWN: o.name = "visible"; with(o, true); break;
		case SDL_EVENT_DROP_FILE: o.name = "filedropped"; with(o, std::string(e.drop.data)); break;
		case SDL_EVENT_GAMEPAD_ADDED: {
			Ref<Pad> p(new Pad);
			p->id = e.gdevice.which;
			p->pad = SDL_OpenGamepad(p->id);
			pads[p->id] = p;
			o.name = "joystickadded";
			o.thing = Ref<Thing>(p.get());
			break;
		}
		case SDL_EVENT_GAMEPAD_REMOVED: {
			auto it = pads.find(e.gdevice.which);
			if (it == pads.end()) continue;
			o.name = "joystickremoved";
			o.thing = Ref<Thing>(it->second.get());
			if (it->second->pad) SDL_CloseGamepad(it->second->pad);
			it->second->pad = nullptr;
			pads.erase(it);
			break;
		}
		case SDL_EVENT_GAMEPAD_BUTTON_DOWN: case SDL_EVENT_GAMEPAD_BUTTON_UP: {
			auto it = pads.find(e.gbutton.which);
			if (it == pads.end() || e.gbutton.button >= std::size(BUTTONS)) continue;
			o.name = e.type == SDL_EVENT_GAMEPAD_BUTTON_DOWN ? "gamepadpressed" : "gamepadreleased";
			o.thing = Ref<Thing>(it->second.get());
			with(o, std::string(BUTTONS[e.gbutton.button]));
			break;
		}
		case SDL_EVENT_GAMEPAD_AXIS_MOTION: {
			auto it = pads.find(e.gaxis.which);
			if (it == pads.end() || e.gaxis.axis >= std::size(AXES)) continue;
			o.name = "gamepadaxis";
			o.thing = Ref<Thing>(it->second.get());
			with(with(o, std::string(AXES[e.gaxis.axis])), std::max(-1.0, double(e.gaxis.value) / 32767));
			break;
		}
		default: continue;
		}
		waiting.push_back(std::move(o));
	}
	return 0;
}
int next(lua_State *L)
{
	if (waiting.empty()) return 0;
	Event e = std::move(waiting.front());
	waiting.pop_front();
	lua_pushstring(L, e.name);
	int n = 1;
	if (e.thing) push(L, e.thing.get()), n++;
	size_t at = 0;
	for (auto &a : e.args) {
		if (a.first == 's') push(L, a.second);
		else if (a.first == 'b') lua_pushboolean(L, e.numbers[at++] != 0);
		else if (a.first == 't') lua_pushlightuserdata(L, reinterpret_cast<void *>(uintptr_t(e.numbers[at++]) + 1));
		else lua_pushnumber(L, e.numbers[at++]);
		n++;
	}
	return n;
}
int poll(lua_State *L) { return lua_pushcfunction(L, safe<next>), 1; }
int quit(lua_State *L)
{
	Event e = make("quit");
	if (lua_type(L, 1) == LUA_TSTRING) with(e, str(L, 1));
	else if (lua_type(L, 1) == LUA_TNUMBER) with(e, lua_tonumber(L, 1));
	waiting.push_back(std::move(e));
	return lua_pushboolean(L, 1), 1;
}
int clearEvents(lua_State *) { return waiting.clear(), 0; }

// ---- keyboard and mouse
int isDown(lua_State *L)
{
	const bool *all = SDL_GetKeyboardState(nullptr);
	for (int i = 1; i <= lua_gettop(L); i++) {
		std::string n = str(L, i);
		for (int c = 0; c < SDL_SCANCODE_COUNT; c++)
			if (all[c] && keyOf(SDL_Scancode(c)) == n) return lua_pushboolean(L, 1), 1;
	}
	return lua_pushboolean(L, 0), 1;
}
int isScancodeDown(lua_State *L)
{
	bool down = false;
	for (int i = 1; i <= lua_gettop(L); i++) down |= SDL_GetKeyboardState(nullptr)[codeOf(str(L, i))];
	return lua_pushboolean(L, down), 1;
}
int getKeyFromScancode(lua_State *L) { return push(L, keyOf(codeOf(str(L, 1)))), 1; }
int setKeyRepeat(lua_State *L) { return repeats = lua_toboolean(L, 1), 0; }
int hasKeyRepeat(lua_State *L) { return lua_pushboolean(L, repeats), 1; }
int setTextInput(lua_State *L) { return lua_toboolean(L, 1) ? SDL_StartTextInput(window) : SDL_StopTextInput(window), 0; }
int hasTextInput(lua_State *L) { return lua_pushboolean(L, SDL_TextInputActive(window)), 1; }
int mousePosition(lua_State *L)
{
	float x, y;
	SDL_GetMouseState(&x, &y);
	return lua_pushnumber(L, double(x)), lua_pushnumber(L, double(y)), 2;
}
int mouseDown(lua_State *L)
{
	SDL_MouseButtonFlags b = SDL_GetMouseState(nullptr, nullptr);
	bool down = false;
	for (int i = 1; i <= lua_gettop(L); i++) {
		int n = integer(L, i);
		down |= (b & SDL_BUTTON_MASK(n == 2 ? SDL_BUTTON_RIGHT : n == 3 ? SDL_BUTTON_MIDDLE : n)) != 0;
	}
	return lua_pushboolean(L, down), 1;
}
int setVisible(lua_State *L) { return lua_toboolean(L, 1) ? SDL_ShowCursor() : SDL_HideCursor(), 0; }
int isVisible(lua_State *L) { return lua_pushboolean(L, SDL_CursorVisible()), 1; }
int setGrabbed(lua_State *L) { return SDL_SetWindowMouseGrab(window, lua_toboolean(L, 1)), 0; }

Pad *pad(lua_State *L) { return check<Pad>(L, 1, "Joystick"); }
int padId(lua_State *L) { return lua_pushinteger(L, lua_Integer(pad(L)->id)), 1; }
int padName(lua_State *L)
{
	const char *n = pad(L)->pad ? SDL_GetGamepadName(pad(L)->pad) : nullptr;
	return lua_pushstring(L, n ? n : "controller"), 1;
}
int padKind(lua_State *L)
{
	static const char *const all[] = {"unknown", "unknown", "xbox360", "xboxone", "ps3", "ps4", "ps5", "switchpro", "joyconleft", "joyconright", "joyconpair"};
	size_t t = pad(L)->pad ? size_t(SDL_GetGamepadType(pad(L)->pad)) : 0;
	return lua_pushstring(L, t < std::size(all) ? all[t] : "unknown"), 1;
}
int padYes(lua_State *L) { return lua_pushboolean(L, 1), 1; }
int padDown(lua_State *L)
{
	bool down = false;
	for (int i = 2; i <= lua_gettop(L); i++)
		for (size_t b = 0; b < std::size(BUTTONS); b++) down |= str(L, i) == BUTTONS[b] && pad(L)->pad && SDL_GetGamepadButton(pad(L)->pad, SDL_GamepadButton(b));
	return lua_pushboolean(L, down), 1;
}
int padAxis(lua_State *L)
{
	double v = 0;
	for (size_t a = 0; a < std::size(AXES); a++)
		if (str(L, 2) == AXES[a] && pad(L)->pad) v = std::max(-1.0, double(SDL_GetGamepadAxis(pad(L)->pad, SDL_GamepadAxis(a))) / 32767);
	return lua_pushnumber(L, v), 1;
}
int getJoysticks(lua_State *L)
{
	lua_newtable(L);
	int n = 0;
	for (auto &p : pads) push(L, p.second.get()), lua_rawseti(L, -2, ++n);
	return 1;
}

// ---- system
int getOS(lua_State *L)
{
	lua_getglobal(L, "love");
	return lua_getfield(L, -1, "_os"), 1;
}
int processors(lua_State *L) { return lua_pushinteger(L, SDL_GetNumLogicalCPUCores()), 1; }
int setClipboard(lua_State *L) { return SDL_SetClipboardText(luaL_checkstring(L, 1)), 0; }
int getClipboard(lua_State *L)
{
	char *s = SDL_GetClipboardText();
	lua_pushstring(L, s ? s : "");
	SDL_free(s);
	return 1;
}
int openURL(lua_State *L) { return lua_pushboolean(L, SDL_OpenURL(luaL_checkstring(L, 1))), 1; }
int powerInfo(lua_State *L)
{
	int s = -1, p = -1;
	static const char *const all[] = {"unknown", "battery", "nobattery", "charging", "charged"};
	int k = int(SDL_GetPowerInfo(&s, &p));
	lua_pushstring(L, k >= 0 && k < 5 ? all[k] : "unknown");
	p < 0 ? lua_pushnil(L) : lua_pushinteger(L, p);
	s < 0 ? lua_pushnil(L) : lua_pushinteger(L, s);
	return 3;
}

// ---- window
int option(lua_State *L, int t, const char *key, int otherwise)
{
	if (!lua_istable(L, t)) return otherwise;
	lua_getfield(L, t, key);
	int v = lua_isnil(L, -1) ? otherwise : lua_isboolean(L, -1) ? lua_toboolean(L, -1) : int(lua_tonumber(L, -1));
	lua_pop(L, 1);
	return v;
}
#ifdef __vita__
int interval = 1;
#endif
int setMode(lua_State *L) // w, h, options
{
	int w = integer(L, 1), h = integer(L, 2);
	bool full = option(L, 3, "fullscreen", 0);
#ifdef __vita__ // one window, which is the screen, and vitaGL instead of the OpenGL of SDL
	if (!window) {
		screen.es = true;
		window = SDL_CreateWindow("dgms", 960, 544, SDL_WINDOW_FULLSCREEN);
		if (!window) fail("Could not create window: %s", SDL_GetError());
		rhi::Window native = vita::openGl();
		screen.w = native.w;
		screen.h = native.h;
		std::string error;
		auto d = rhi::open(rhi::Api::gles, native, error);
		if (!d) fail("%s", error.c_str());
		startGraphics(std::move(d));
	}
	(void)w, (void)h, (void)full;
	vita::sync(interval = option(L, 3, "vsync", 1));
	measure();
	return lua_pushboolean(L, 1), 1;
#else
	if (!window) {
		SDL_GL_SetAttribute(SDL_GL_CONTEXT_PROFILE_MASK, screen.es ? SDL_GL_CONTEXT_PROFILE_ES : SDL_GL_CONTEXT_PROFILE_CORE);
		SDL_GL_SetAttribute(SDL_GL_DOUBLEBUFFER, 1);
		SDL_GL_SetAttribute(SDL_GL_DEPTH_SIZE, 0);
		SDL_GL_SetAttribute(SDL_GL_STENCIL_SIZE, 0);
		SDL_GL_SetAttribute(SDL_GL_ALPHA_SIZE, 0);
		SDL_GL_SetAttribute(SDL_GL_FRAMEBUFFER_SRGB_CAPABLE, 0);
		SDL_WindowFlags f = (screen.none ? 0 : SDL_WINDOW_OPENGL) | SDL_WINDOW_HIGH_PIXEL_DENSITY | (full ? SDL_WINDOW_FULLSCREEN : 0) | (screen.hidden ? SDL_WINDOW_HIDDEN : 0);
		if (option(L, 3, "resizable", 0)) f |= SDL_WINDOW_RESIZABLE;
		window = SDL_CreateWindow("dgms", w, h, f);
		if (!window) fail("Could not create window: %s", SDL_GetError());
		if (!screen.none) for (int v : screen.es ? std::initializer_list<int>{32, 31, 30} : std::initializer_list<int>{46, 43, 33}) { // the newest there is
			SDL_GL_SetAttribute(SDL_GL_CONTEXT_MAJOR_VERSION, v / 10);
			SDL_GL_SetAttribute(SDL_GL_CONTEXT_MINOR_VERSION, v % 10);
			if ((context = SDL_GL_CreateContext(window))) break;
		}
		if (!context && !screen.none) fail("Could not create a context for OpenGL%s: %s", screen.es ? " ES 3.0" : " 3.3", SDL_GetError());
		rhi::Window native;
		native.load = [](const char *n) { return reinterpret_cast<void *>(SDL_GL_GetProcAddress(n)); };
		native.swap = [](void *of) { SDL_GL_SwapWindow(static_cast<SDL_Window *>(of)); };
		native.of = window;
		SDL_GetWindowSizeInPixels(window, &native.w, &native.h);
		screen.w = native.w;
		screen.h = native.h;
		std::string error;
		auto d = rhi::open(screen.none ? rhi::Api::none : screen.es ? rhi::Api::gles : rhi::Api::gl, native, error);
		if (!d) fail("%s", error.c_str());
		startGraphics(std::move(d));
	} else {
		flush();
		SDL_SetWindowFullscreen(window, full);
		if (!full) SDL_SetWindowSize(window, w, h);
		SDL_SyncWindow(window);
	}
	int mw = option(L, 3, "minwidth", 1), mh = option(L, 3, "minheight", 1);
	SDL_SetWindowMinimumSize(window, std::min(mw, w), std::min(mh, h));
	if (context) SDL_GL_SetSwapInterval(option(L, 3, "vsync", 1));
	measure();
	return lua_pushboolean(L, 1), 1;
#endif
}
int setTitle(lua_State *L) { return SDL_SetWindowTitle(window, luaL_checkstring(L, 1)), 0; }
int getFullscreen(lua_State *L) { return lua_pushboolean(L, (SDL_GetWindowFlags(window) & SDL_WINDOW_FULLSCREEN) != 0), lua_pushliteral(L, "desktop"), 2; }
int setFullscreen(lua_State *L)
{
	flush();
	bool ok = SDL_SetWindowFullscreen(window, lua_toboolean(L, 1));
	SDL_SyncWindow(window);
	measure();
	return lua_pushboolean(L, ok), 1;
}
int isOpen(lua_State *L) { return lua_pushboolean(L, window != nullptr), 1; }
int hasFocus(lua_State *L) { return lua_pushboolean(L, (SDL_GetWindowFlags(window) & SDL_WINDOW_INPUT_FOCUS) != 0), 1; }
int windowVisible(lua_State *L) { return lua_pushboolean(L, (SDL_GetWindowFlags(window) & (SDL_WINDOW_HIDDEN | SDL_WINDOW_MINIMIZED)) == 0), 1; }
int setDisplaySleep(lua_State *L) { return lua_toboolean(L, 1) ? SDL_EnableScreenSaver() : SDL_DisableScreenSaver(), 0; }
#ifdef __vita__
int setVSync(lua_State *L) { return vita::sync(interval = integer(L, 1)), 0; }
int getVSync(lua_State *L) { return lua_pushinteger(L, interval), 1; }
#else
int setVSync(lua_State *L) { return SDL_GL_SetSwapInterval(integer(L, 1)), 0; }
int getVSync(lua_State *L)
{
	int v = 0;
	SDL_GL_GetSwapInterval(&v);
	return lua_pushinteger(L, v), 1;
}
#endif
int windowScale(lua_State *L) { return lua_pushnumber(L, screen.scale), 1; }
int safeArea(lua_State *L)
{
	SDL_Rect r{0, 0, screen.w, screen.h};
	SDL_GetWindowSafeArea(window, &r);
	for (int v : {r.x, r.y, r.w, r.h}) lua_pushinteger(L, v);
	return 4;
}
int getMode(lua_State *L)
{
	lua_pushnumber(L, double(screen.w) / double(screen.scale));
	lua_pushnumber(L, double(screen.h) / double(screen.scale));
	lua_newtable(L);
	getFullscreen(L);
	lua_pop(L, 1);
	return lua_setfield(L, -2, "fullscreen"), 3;
}
int getDesktop(lua_State *L)
{
	const SDL_DisplayMode *m = SDL_GetDesktopDisplayMode(SDL_GetPrimaryDisplay());
	return lua_pushinteger(L, m ? m->w : 0), lua_pushinteger(L, m ? m->h : 0), 2;
}
// The dialog answers in a thread of its own; the answer waits for the next look at the events
struct Asked {
	int f;
	std::vector<std::string> names, filters;
	std::string error;
	bool done = false;
	std::vector<SDL_DialogFileFilter> list;
};
std::mutex answers;
std::vector<Asked *> asked;
void answered(void *of, const char *const *files, int)
{
	std::lock_guard g(answers);
	auto *a = static_cast<Asked *>(of);
	if (!files) a->error = SDL_GetError();
	else
		for (; *files; files++) a->names.push_back(*files);
	a->done = true;
}
int showFileDialog(lua_State *L) // kind, answer, options
{
	static const char *const kinds[] = {"openfile", "openfolder", "savefile", nullptr};
	int kind = luaL_checkoption(L, 1, nullptr, kinds);
	auto *a = new Asked;
	lua_pushvalue(L, 2);
	a->f = luaL_ref(L, LUA_REGISTRYINDEX);
	std::string name;
	if (lua_istable(L, 3)) {
		lua_getfield(L, 3, "defaultname");
		if (!lua_isnil(L, -1)) name = str(L, -1);
		lua_getfield(L, 3, "filters");
		if (lua_istable(L, -1))
			for (lua_pushnil(L); lua_next(L, -2); lua_pop(L, 1)) a->filters.push_back(lua_tostring(L, -2)), a->filters.push_back(lua_tostring(L, -1));
	}
	for (size_t i = 0; i + 1 < a->filters.size(); i += 2) a->list.push_back({a->filters[i].c_str(), a->filters[i + 1].c_str()});
	{
		std::lock_guard g(answers);
		asked.push_back(a);
	}
	const char *at = name.empty() ? nullptr : name.c_str();
	if (kind == 0) SDL_ShowOpenFileDialog(answered, a, window, a->list.data(), int(a->list.size()), at, false);
	else if (kind == 1) SDL_ShowOpenFolderDialog(answered, a, window, at, false);
	else SDL_ShowSaveFileDialog(answered, a, window, a->list.data(), int(a->list.size()), at);
	return 0;
}
int answer(lua_State *L) // called by the loop of the game
{
	std::vector<Asked *> done;
	{
		std::lock_guard g(answers);
		for (size_t i = asked.size(); i-- > 0;)
			if (asked[i]->done) done.push_back(asked[i]), asked.erase(asked.begin() + long(i));
	}
	for (Asked *a : done) {
		lua_rawgeti(L, LUA_REGISTRYINDEX, a->f);
		luaL_unref(L, LUA_REGISTRYINDEX, a->f);
		lua_newtable(L);
		int n = 0;
		for (auto &s : a->names) push(L, s), lua_rawseti(L, -2, ++n);
		lua_pushnil(L);
		a->error.empty() ? lua_pushnil(L) : lua_pushstring(L, a->error.c_str());
		delete a;
		lua_call(L, 3, 0);
	}
	return 0;
}
} // namespace

void present() { endPicture(); }

void openSystem(lua_State *L)
{
	if (!began) {
		began = SDL_GetPerformanceCounter();
		seed(0x0139408DCBBF7A44ull);
		SDL_SetHint(SDL_HINT_WINDOWS_CLOSE_ON_ALT_F4, "1");
	}
#define F(name, f) {name, safe<f>},
#define END {nullptr, nullptr}
	static const luaL_Reg timer[] = {F("getTime", getTime) F("step", step) F("getDelta", getDelta) F("getFPS", getFPS) F("sleep", love::sleep) END};
	part(L, "timer", timer);
	static const luaL_Reg math[] = {F("random", random) F("setRandomSeed", setRandomSeed) F("getRandomState", getRandomState) F("setRandomState", setRandomState) F("newTransform", newTransform) F("triangulate", triangulate) END};
	part(L, "math", math);
	static const luaL_Reg t[] = {F("setTransformation", tSet) F("reset", tReset) F("setMatrix", tSetMatrix) END};
	methods(L, "Transform", t);
	static const luaL_Reg system[] = {F("getOS", getOS) F("getProcessorCount", processors) F("setClipboardText", setClipboard) F("getClipboardText", getClipboard) F("openURL", openURL) F("getPowerInfo", powerInfo) END};
	part(L, "system", system);
	static const luaL_Reg event[] = {F("pump", pump) F("poll", poll) F("quit", quit) F("clear", clearEvents) F("answer", answer) END};
	part(L, "event", event);
	static const luaL_Reg keyboard[] = {F("isDown", isDown) F("isScancodeDown", isScancodeDown) F("getKeyFromScancode", getKeyFromScancode) F("setKeyRepeat", setKeyRepeat) F("hasKeyRepeat", hasKeyRepeat) F("setTextInput", setTextInput) F("hasTextInput", hasTextInput) END};
	part(L, "keyboard", keyboard);
	static const luaL_Reg mouse[] = {F("getPosition", mousePosition) F("isDown", mouseDown) F("setVisible", setVisible) F("isVisible", isVisible) F("setGrabbed", setGrabbed) END};
	part(L, "mouse", mouse);
	static const luaL_Reg joystick[] = {F("getJoysticks", getJoysticks) END};
	part(L, "joystick", joystick);
	static const luaL_Reg p[] = {F("getID", padId) F("getName", padName) F("getGamepadType", padKind) F("isGamepad", padYes) F("isConnected", padYes) F("isGamepadDown", padDown) F("getGamepadAxis", padAxis) END};
	methods(L, "Joystick", p);
	static const luaL_Reg win[] = {F("setMode", setMode) F("updateMode", setMode) F("getMode", getMode) F("setTitle", setTitle) F("getFullscreen", getFullscreen) F("setFullscreen", setFullscreen) F("isOpen", isOpen) F("hasFocus", hasFocus) F("isVisible", windowVisible) F("setDisplaySleepEnabled", setDisplaySleep) F("setVSync", setVSync) F("getVSync", getVSync) F("getDPIScale", windowScale) F("getSafeArea", safeArea) F("getDesktopDimensions", getDesktop) F("showFileDialog", showFileDialog) END};
	part(L, "window", win);
#undef F
#undef END
}
void useRandom(lua_State *L) // the rules in C++ roll the same dice without going through Lua
{
	ownRandom = upTo;
	ownRandomLua = safe<random>;
	(void)L;
}
void closeWindow()
{
	closeGraphics();
	pads.clear();
	waiting.clear();
	if (context) SDL_GL_DestroyContext(context);
	if (window) SDL_DestroyWindow(window);
	context = nullptr;
	window = nullptr;
}

} // namespace dgms::love
