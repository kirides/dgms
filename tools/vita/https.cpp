// The module "https" of LÖVE 12 for the loader (tools/android/loader), which LÖVE 11.5 does not have, as far as the loader needs it:
//   code, body = https.request(url, { headers = { name = text } })      code 0: no answer; body then says why
#include <string>
#include <string.h>
#include <lua.hpp>
#include <curl/curl.h>
#include <arpa/inet.h>
#include <psp2/net/net.h>
#include <psp2/net/netctl.h>
#include <psp2/sysmodule.h>

// curl asks with this whether a host is an address. The one of the SDK says yes to every name, and then the server is not told which site is
// meant and its certificate does not fit. (-Wl,--wrap in CMakeLists.txt)
extern "C" int __wrap_inet_pton(int family, const char *text, void *to)
{
	unsigned char out[4];
	int part = 0, digits = 0, value = 0;
	if (family != AF_INET)
		return 0;
	for (const char *c = text;; c++)
		if (*c >= '0' && *c <= '9' && digits < 3)
		{
			value = value * 10 + *c - '0';
			digits++;
		}
		else if ((*c == '.' || !*c) && digits && value < 256 && part < 4)
		{
			out[part++] = value;
			digits = value = 0;
			if (!*c)
				break;
		}
		else
			return 0;
	if (part != 4)
		return 0;
	memcpy(to, out, 4);
	return 1;
}

static size_t collect(char *data, size_t size, size_t count, void *body)
{
	((std::string *) body)->append(data, size * count);
	return size * count;
}

static void start()
{
	static char pool[1024 * 1024];
	static bool started = false;
	if (started)
		return;
	started = true;
	sceSysmoduleLoadModule(SCE_SYSMODULE_NET);
	SceNetInitParam param = {pool, sizeof(pool), 0};
	sceNetInit(&param); // says no when it runs already, which is as good
	sceNetCtlInit();
	curl_global_init(CURL_GLOBAL_ALL);
}

static int request(lua_State *L)
{
	const char *url = luaL_checkstring(L, 1);
	curl_slist *headers = nullptr;
	if (lua_istable(L, 2))
	{
		lua_getfield(L, 2, "headers");
		if (lua_istable(L, -1))
			for (lua_pushnil(L); lua_next(L, -2); lua_pop(L, 1))
				if (lua_type(L, -2) == LUA_TSTRING && lua_isstring(L, -1))
					headers = curl_slist_append(headers, (std::string(lua_tostring(L, -2)) + ": " + lua_tostring(L, -1)).c_str());
		lua_pop(L, 1);
	}
	start();
	std::string *body = new std::string;
	long code = 0;
	char why[CURL_ERROR_SIZE] = "";
	CURL *curl = curl_easy_init();
	curl_easy_setopt(curl, CURLOPT_ERRORBUFFER, why);
	curl_easy_setopt(curl, CURLOPT_URL, url);
	curl_easy_setopt(curl, CURLOPT_HTTPHEADER, headers);
	curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, collect);
	curl_easy_setopt(curl, CURLOPT_WRITEDATA, body);
	curl_easy_setopt(curl, CURLOPT_PROTOCOLS_STR, "http,https");
	curl_easy_setopt(curl, CURLOPT_REDIR_PROTOCOLS_STR, "https"); // a redirect must not take the login off https
	curl_easy_setopt(curl, CURLOPT_FOLLOWLOCATION, 1L);
	curl_easy_setopt(curl, CURLOPT_MAXREDIRS, 5L);
	curl_easy_setopt(curl, CURLOPT_CAINFO, "app0:/cacert.pem"); // the console's own list is as old as its system
	curl_easy_setopt(curl, CURLOPT_NOSIGNAL, 1L);
	curl_easy_setopt(curl, CURLOPT_CONNECTTIMEOUT, 15L);
	curl_easy_setopt(curl, CURLOPT_LOW_SPEED_LIMIT, 100L); // bytes per second, for so many seconds: then it has broken off
	curl_easy_setopt(curl, CURLOPT_LOW_SPEED_TIME, 20L);
	CURLcode result = curl_easy_perform(curl);
	curl_easy_getinfo(curl, CURLINFO_RESPONSE_CODE, &code);
	curl_easy_cleanup(curl);
	curl_slist_free_all(headers);
	if (result == CURLE_OK)
	{
		lua_pushinteger(L, code);
		lua_pushlstring(L, body->data(), body->size());
	}
	else
	{
		lua_pushinteger(L, 0);
		lua_pushstring(L, why[0] ? why : curl_easy_strerror(result));
	}
	delete body;
	return 2;
}

extern "C" int luaopen_https(lua_State *L)
{
	lua_newtable(L);
	lua_pushcfunction(L, request);
	lua_setfield(L, -2, "request");
	return 1;
}
