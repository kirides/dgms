// The module "https" of LÖVE 12 for the loader (tools/android/loader), which LÖVE 11.5 does not have, as far as the loader needs it:
//   code, body = https.request(url, { headers = { name = text } })      code 0: no answer; body then says why
#include <string>
#include <string.h>
#include <lua.hpp>
#include <curl/curl.h>
#include <openssl/ssl.h>
#include <openssl/x509_vfy.h>
#include <stdio.h>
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

const char *vita_folder(); // vita.cpp

// Whom to trust: roots.bin beside the program, made by package.py. For each root certificate two lengths (32 bits), its subject and the certificate itself.
// Unpacking all 120 for each connection took 2.4 s in Vita3K and many times that on the console, longer than a connection may take. So only
// those are unpacked that have the name of an issuer that is asked for. Everything is checked as always.
static std::string roots;

static int issuer(X509 **found, X509_STORE_CTX *check, X509 *of)
{
	unsigned char *name = nullptr;
	int length = i2d_X509_NAME(X509_get_issuer_name(of), &name);
	for (size_t at = 0; length > 0 && at + 8 <= roots.size();)
	{
		uint32_t n[2];
		memcpy(n, roots.data() + at, 8);
		at += 8;
		if (n[0] > roots.size() - at || n[1] > roots.size() - at - n[0])
			break;
		if (n[0] == (uint32_t) length && !memcmp(roots.data() + at, name, length))
		{
			const unsigned char *data = (const unsigned char *) roots.data() + at + n[0];
			if (X509 *root = d2i_X509(nullptr, &data, n[1]))
			{
				X509_STORE_add_cert(X509_STORE_CTX_get0_store(check), root);
				X509_free(root);
			}
		}
		at += (size_t) n[0] + n[1];
	}
	OPENSSL_free(name);
	return X509_STORE_CTX_get1_issuer(found, check, of);
}

static CURLcode trust(CURL *, void *context, void *)
{
	X509_STORE_set_get_issuer(SSL_CTX_get_cert_store((SSL_CTX *) context), issuer);
	return CURLE_OK;
}

static size_t collect(char *data, size_t size, size_t count, void *body)
{
	((std::string *) body)->append(data, size * count);
	return size * count;
}

static void network()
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
}

static void start()
{
	static bool started = false;
	if (started)
		return;
	started = true;
	network();
	curl_global_init(CURL_GLOBAL_ALL);
	if (FILE *f = fopen((std::string(vita_folder()) + "roots.bin").c_str(), "rb"))
	{
		char part[16384];
		for (size_t n; (n = fread(part, 1, sizeof(part), f)) > 0;)
			roots.append(part, n);
		fclose(f);
	}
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
	curl_easy_setopt(curl, CURLOPT_CAINFO, nullptr); // trust() instead; the console's own list is as old as its system
	curl_easy_setopt(curl, CURLOPT_CAPATH, nullptr);
	curl_easy_setopt(curl, CURLOPT_SSL_CTX_FUNCTION, trust);
	curl_easy_setopt(curl, CURLOPT_IPRESOLVE, CURL_IPRESOLVE_V4); // the console knows no other
	curl_easy_setopt(curl, CURLOPT_NOSIGNAL, 1L);
	curl_easy_setopt(curl, CURLOPT_CONNECTTIMEOUT, 30L); // it computes slowly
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

// connected() -> false when the console has no network, neither Wi-Fi nor 3G; true also while it connects, and when it does not say.
// To be called before the first thread that uses request().
static int connected(lua_State *L)
{
	network();
	int state = SCE_NETCTL_STATE_CONNECTED;
	lua_pushboolean(L, sceNetCtlInetGetState(&state) < 0 || state != SCE_NETCTL_STATE_DISCONNECTED);
	return 1;
}

void vita_network() { network(); } // for sync.cpp

extern "C" int luaopen_https(lua_State *L)
{
	lua_newtable(L);
	lua_pushcfunction(L, request);
	lua_setfield(L, -2, "request");
	lua_pushcfunction(L, connected);
	lua_setfield(L, -2, "connected");
	return 1;
}
