// Lets the launcher talk to Syncthing (tools/syncthing) on a thread of its own, for cross-save (src/syncvita.lua). On the Vita it is part of
// the engine; elsewhere it is only built for tests/test_syncvita.lua.
//   S = require("dgms.sync")
//   S.names(path) -> { name, ... } or nil                      the files in a folder anywhere on the device; S.make(path) -> whether it is there
//   S.look(path) -> { folder, ... }, { file, ... } or nil      the same, told apart
//   S.begin{ home, name, look = ms }                           which devices are there
//   S.begin{ home, name, id, host, port, folder, dir }         makes the folder `dir` the same as `folder` of the device `id`, once. host and
//                                                              port: where it was the last time, or none
//   S.poll() -> nil while it works, then once { over, why, own, host, port, got, devices = { { id, host, port }, ... } }
//     over: "done", or as in client.h; own: the ID of this device
//   S.stop()                                                   ends it soon; poll() still has to be asked
#include <lua.hpp>
#include <dirent.h>
#include <sys/stat.h>
#include <string.h>
#include <atomic>
#include "../syncthing/client.h"
#ifdef __vita__
#include <SDL.h>
void vita_network(); // https.cpp
#else
#include <thread>
#endif

using namespace syncing;

namespace
{

struct Job
{
	Bytes home, name, folder, dir;
	Device to;
	int look = 0;
	// what came of it
	const char *over = "failed";
	Bytes why, own;
	int got = 0;
	std::vector<Device> devices;
	std::atomic<bool> stop, ended;
	Job() : stop(false), ended(false) { to.port = 0; }
};

Job *job = nullptr; // only the main thread sets it

const char *const ENDS[] = {"stopped", "done", "offline", "stranger", "unshared", "wrong", "failed", "stuck"};

void work(Job &j)
{
#ifdef __vita__
	vita_network();
#endif
	Client client(j.home, j.name);
	if (!client.ready(j.why))
		return;
	j.own = idText(client.id());
	auto stop = [&j] { return j.stop.load(); };
	if (j.look)
	{
		j.devices = client.look(j.look, stop);
		j.over = "done";
		return;
	}
	client.said = [&j](const char *what, const Bytes &) { j.got += !strcmp(what, "got"); };
	Client::End end = Client::OFFLINE;
	if (!j.to.host.empty())
		end = client.run(j.to, j.folder, j.dir, true, j.why, stop);
	if (end == Client::OFFLINE || end == Client::WRONG) // it may have another address today
		for (const Device &d : client.look(5000, stop))
			if (d.id == j.to.id && !stop())
			{
				j.to = d;
				j.why.clear();
				end = client.run(j.to, j.folder, j.dir, true, j.why, stop);
				break;
			}
	j.over = ENDS[stop() ? Client::STOPPED : end];
}

int thread(void *of)
{
	Job &j = *(Job *) of;
	try
	{
		work(j);
	}
	catch (const std::exception &e)
	{
		j.over = "failed";
		j.why = e.what();
	}
	j.ended = true;
	return 0;
}

Bytes text(lua_State *L, const char *key)
{
	lua_getfield(L, 1, key);
	size_t n = 0;
	const char *s = lua_tolstring(L, -1, &n);
	Bytes out(s ? s : "", s ? n : 0);
	lua_pop(L, 1);
	return out;
}

int number(lua_State *L, const char *key)
{
	lua_getfield(L, 1, key);
	int n = (int) lua_tointeger(L, -1);
	lua_pop(L, 1);
	return n;
}

int begin(lua_State *L)
{
	luaL_checktype(L, 1, LUA_TTABLE);
	if (job)
		return lua_pushboolean(L, 0), 1;
	Job *j = new Job;
	j->home = text(L, "home");
	j->name = text(L, "name");
	j->look = number(L, "look");
	j->folder = text(L, "folder");
	j->dir = text(L, "dir");
	j->to.host = text(L, "host");
	j->to.port = number(L, "port");
	bool fine = j->look > 0 || idBytes(text(L, "id"), j->to.id);
#ifdef __vita__
	SDL_Thread *t = fine ? SDL_CreateThreadWithStackSize(thread, "sync", 512 * 1024, j) : nullptr;
	if (t)
		SDL_DetachThread(t);
	fine = t != nullptr;
#else
	if (fine)
		std::thread(thread, j).detach();
#endif
	if (fine)
		job = j;
	else
		delete j;
	lua_pushboolean(L, fine);
	return 1;
}

void set(lua_State *L, const char *key, const Bytes &value)
{
	lua_pushlstring(L, value.data(), value.size());
	lua_setfield(L, -2, key);
}

int poll(lua_State *L)
{
	if (!job || !job->ended)
		return lua_pushnil(L), 1;
	lua_newtable(L);
	set(L, "over", job->over);
	set(L, "why", job->why);
	set(L, "own", job->own);
	set(L, "host", job->to.host);
	lua_pushinteger(L, job->to.port);
	lua_setfield(L, -2, "port");
	lua_pushinteger(L, job->got);
	lua_setfield(L, -2, "got");
	lua_newtable(L);
	int n = 0;
	for (const Device &d : job->devices)
	{
		lua_newtable(L);
		set(L, "id", idText(d.id));
		set(L, "host", d.host);
		lua_pushinteger(L, d.port);
		lua_setfield(L, -2, "port");
		lua_rawseti(L, -2, ++n);
	}
	lua_setfield(L, -2, "devices");
	delete job;
	job = nullptr;
	return 1;
}

int stop(lua_State *)
{
	if (job)
		job->stop = true;
	return 0;
}

int names(lua_State *L)
{
	DIR *dir = opendir(luaL_checkstring(L, 1));
	if (!dir)
		return lua_pushnil(L), 1;
	lua_newtable(L);
	int n = 0;
	while (dirent *e = readdir(dir))
		if (strcmp(e->d_name, ".") && strcmp(e->d_name, ".."))
		{
			lua_pushstring(L, e->d_name);
			lua_rawseti(L, -2, ++n);
		}
	closedir(dir);
	return 1;
}

bool isFolder(const std::string &dir, const dirent *e)
{
#ifdef __vita__
	(void) dir;
	return SCE_S_ISDIR(e->d_stat.st_mode); // it comes with the name, asking again would be slow
#else
	struct stat s;
	return stat((dir + "/" + e->d_name).c_str(), &s) == 0 && S_ISDIR(s.st_mode);
#endif
}

int look(lua_State *L)
{
	const char *path = luaL_checkstring(L, 1);
	DIR *dir = opendir(path);
	if (!dir)
		return lua_pushnil(L), 1;
	lua_newtable(L);
	lua_newtable(L);
	int folders = 0, files = 0;
	while (dirent *e = readdir(dir))
		if (strcmp(e->d_name, ".") && strcmp(e->d_name, ".."))
		{
			bool folder = isFolder(path, e);
			lua_pushstring(L, e->d_name);
			lua_rawseti(L, folder ? -3 : -2, folder ? ++folders : ++files);
		}
	closedir(dir);
	return 2;
}

int make(lua_State *L)
{
	const char *path = luaL_checkstring(L, 1);
	mkdir(path, 0777);
	DIR *dir = opendir(path);
	if (dir)
		closedir(dir);
	lua_pushboolean(L, dir != nullptr);
	return 1;
}

}

extern "C" int luaopen_dgms_sync(lua_State *L)
{
	static const luaL_Reg LIST[] = {{"begin", begin}, {"poll", poll}, {"stop", stop}, {"names", names}, {"look", look}, {"make", make}, {nullptr, nullptr}};
	lua_newtable(L);
	for (const luaL_Reg *r = LIST; r->name; r++)
	{
		lua_pushcfunction(L, r->func);
		lua_setfield(L, -2, r->name);
	}
	return 1;
}
