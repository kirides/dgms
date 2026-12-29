// A small Syncthing device: keeps one flat folder the same as on a computer or phone that runs Syncthing, in the same network. For systems
// Syncthing itself does not run on, such as the PS Vita. Needs OpenSSL 1.1.1 and BSD sockets, nothing of the game or of LÖVE.
//
// What it leaves out: folders in the folder, links, permissions, other networks (global discovery, relays), encrypted folders, and it only
// calls others, nobody can call it. It talks to one device; Syncthing there passes everything on to the others.
#pragma once
#include "wire.h"
#include <functional>
#include <map>

struct ssl_st;
struct ssl_ctx_st;

namespace syncing {

struct File
{
	uint64_t size = 0, seconds = 0, nanos = 0; // of the file here
	bool deleted = false, invalid = false;
	uint64_t by = 0; // who changed it last
	Version version;
	std::vector<Bytes> blocks; // SHA-256 of each
	uint32_t block = 128 * 1024;
};

// The folder on this device, and `list`, the file that remembers its versions
class Folder
{
public:
	Folder(const Bytes &dir, const Bytes &list, uint64_t self) : dir(dir), list(list), self(self) {}
	// Finds what was changed here. Returns false and says why when the folder can't be used. any: whether something has changed.
	bool scan(bool &any, Bytes &why);
	bool save();
	static bool fits(const Bytes &name); // no path, nothing hidden, and allowed on every system
	Bytes path(const Bytes &name) const { return dir + "/" + name; }
	bool same(const Bytes &name, const File &f) const; // Is it on the disk as we know it?
	bool place(const Bytes &temporary, const Bytes &name); // over what is there
	Bytes conflict(const Bytes &name) const; // a free name for the copy that has lost

	Bytes dir, list;
	uint64_t self;
	std::map<Bytes, File> files;

private:
	bool load();
	bool loaded = false;
};

struct Device
{
	Bytes id, host; // id: 32 bytes
	int port;
};

class Client
{
public:
	// home: where the key and the list are kept; name: of this device, as the other side shows it
	Client(const Bytes &home, const Bytes &name);
	~Client();
	bool ready(Bytes &why); // makes the key at the first start
	const Bytes &id() const { return own; }

	// Asks around in the network. Devices with Syncthing answer at once, but at the latest after 30 s.
	std::vector<Device> look(int milliseconds, const std::function<bool()> &stop = nullptr);

	enum End
	{
		STOPPED,  // stop() said so
		DONE,     // once: all is the same on both sides
		OFFLINE,  // no answer, or the connection broke
		STRANGER, // the other side does not know this device yet: it has to be added there
		UNSHARED, // it knows us, but does not share the folder with us
		WRONG,    // another device answered
		FAILED,   // something is wrong here, see why
		STUCK     // once: it is connected, but nothing goes on and the two sides are not the same
	};
	// Keeps the folder the same until something ends it. once: until both sides are the same.
	End run(const Device &to, const Bytes &folder, const Bytes &dir, bool once, Bytes &why, const std::function<bool()> &stop = nullptr);
	void rescan() { due = 0; }

	uint64_t largest = 64 * 1024 * 1024; // files above it stay away
	int still = 30 * 1000; // ms without anything new until `once` ends as STUCK
	std::function<void(const char *what, const Bytes &name)> said; // "got", "removed", "conflict", "shared"

private:
	struct Link;
	bool key(Bytes &why);
	Bytes home, name, own;
	ssl_ctx_st *context = nullptr;
	int64_t due = 0;
};

}
