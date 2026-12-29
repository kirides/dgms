// The console's own keyboard, for src/ui/vitakeys.lua. SDL opens it as well, but never says which language it is to have: then the system
// refuses to show it (SCE_COMMON_DIALOG_ERROR_NOT_CONFIGURED). SDL also can't start it with the text that is there.
//   K = require("vita.keyboard")
//   K.open(title, text) -> true, or nil and the number of the error
//   K.poll() -> nil while it is open, then once the new text, or false when it was closed without "Enter"
#include <lua.hpp>
#include <string.h>
#include <psp2/apputil.h>
#include <psp2/ime_dialog.h>
#include <psp2/system_param.h>
#include <string>

namespace
{

const size_t MOST = 512; // letters
SceWChar16 heading[SCE_IME_DIALOG_MAX_TITLE_LENGTH + 1], before[MOST + 1], after[MOST + 1]; // the dialog goes on reading them
bool opened = false;

void widen(const char *from, SceWChar16 *to, size_t most)
{
	size_t n = 0;
	for (const unsigned char *s = (const unsigned char *) from; *s;)
	{
		int more = *s < 0x80 ? 0 : *s < 0xE0 ? 1 : *s < 0xF0 ? 2 : 3;
		unsigned code = more ? *s & (0x3F >> more) : *s;
		for (s++; more && (*s & 0xC0) == 0x80; more--)
			code = code << 6 | (*s++ & 0x3F);
		if (n + (code > 0xFFFF ? 2 : 1) > most)
			break;
		if (code > 0xFFFF)
		{
			to[n++] = 0xD800 + ((code - 0x10000) >> 10);
			code = 0xDC00 + ((code - 0x10000) & 0x3FF);
		}
		to[n++] = code;
	}
	to[n] = 0;
}

std::string narrow(const SceWChar16 *from)
{
	std::string out;
	for (; *from; from++)
	{
		unsigned code = *from;
		if (code >= 0xD800 && code < 0xDC00 && from[1] >= 0xDC00 && from[1] < 0xE000)
			code = 0x10000 + ((code - 0xD800) << 10) + (*++from - 0xDC00);
		if (code < 0x80)
			out += (char) code;
		else
		{
			int more = code < 0x800 ? 1 : code < 0x10000 ? 2 : 3;
			out += (char) ((0xFF00 >> (more + 1) & 0xFF) | code >> 6 * more);
			while (more--)
				out += (char) (0x80 | (code >> 6 * more & 0x3F));
		}
	}
	return out;
}

int configure()
{
	static bool done = false;
	if (done)
		return 0;
	SceAppUtilInitParam init;
	SceAppUtilBootParam boot;
	memset(&init, 0, sizeof(init));
	memset(&boot, 0, sizeof(boot));
	sceAppUtilInit(&init, &boot); // fails when somebody has done it already
	SceCommonDialogConfigParam config;
	sceCommonDialogConfigParamInit(&config);
	int value;
	if (sceAppUtilSystemParamGetInt(SCE_SYSTEM_PARAM_ID_LANG, &value) >= 0)
		config.language = (SceSystemParamLang) value;
	if (sceAppUtilSystemParamGetInt(SCE_SYSTEM_PARAM_ID_ENTER_BUTTON, &value) >= 0)
		config.enterButtonAssign = (SceSystemParamEnterButtonAssign) value;
	int wrong = sceCommonDialogSetConfigParam(&config);
	done = wrong >= 0;
	return wrong;
}

int open(lua_State *L)
{
	int wrong = configure();
	if (wrong >= 0)
	{
		widen(luaL_checkstring(L, 1), heading, SCE_IME_DIALOG_MAX_TITLE_LENGTH);
		widen(luaL_checkstring(L, 2), before, MOST);
		memcpy(after, before, sizeof(after));
		SceImeDialogParam param;
		sceImeDialogParamInit(&param);
		param.type = SCE_IME_TYPE_DEFAULT;
		param.option = SCE_IME_OPTION_NO_AUTO_CAPITALIZATION | SCE_IME_OPTION_NO_ASSISTANCE;
		param.dialogMode = SCE_IME_DIALOG_DIALOG_MODE_WITH_CANCEL;
		param.textBoxMode = SCE_IME_DIALOG_TEXTBOX_MODE_WITH_CLEAR;
		param.title = heading;
		param.maxTextLength = MOST;
		param.initialText = before;
		param.inputTextBuffer = after;
		wrong = sceImeDialogInit(&param);
	}
	if (wrong < 0)
	{
		lua_pushnil(L);
		lua_pushnumber(L, (unsigned) wrong);
		return 2;
	}
	opened = true;
	lua_pushboolean(L, 1);
	return 1;
}

int poll(lua_State *L)
{
	if (opened && sceImeDialogGetStatus() == SCE_COMMON_DIALOG_STATUS_RUNNING)
		return lua_pushnil(L), 1;
	SceImeDialogResult result;
	memset(&result, 0, sizeof(result));
	bool entered = opened && sceImeDialogGetResult(&result) >= 0 && result.button == SCE_IME_DIALOG_BUTTON_ENTER;
	if (opened)
		sceImeDialogTerm();
	opened = false;
	if (entered)
	{
		std::string text = narrow(after);
		lua_pushlstring(L, text.data(), text.size());
	}
	else
		lua_pushboolean(L, 0);
	return 1;
}

}

extern "C" int luaopen_vita_keyboard(lua_State *L)
{
	lua_newtable(L);
	lua_pushcfunction(L, open);
	lua_setfield(L, -2, "open");
	lua_pushcfunction(L, poll);
	lua_setfield(L, -2, "poll");
	return 1;
}
