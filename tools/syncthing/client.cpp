#include "client.h"
#include <arpa/inet.h>
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <netdb.h>
#include <netinet/in.h>
#include <netinet/tcp.h>
#include <openssl/err.h>
#include <openssl/evp.h>
#include <openssl/pem.h>
#include <openssl/rand.h>
#include <openssl/sha.h>
#include <openssl/ssl.h>
#include <openssl/x509v3.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/select.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/time.h>
#include <time.h>
#include <unistd.h>
#include <algorithm>
#include <set>

namespace syncing {

static const uint32_t MAGIC = 0x2EA7D90B;
static const uint32_t LONGEST = 24 * 1024 * 1024; // bytes of one message; a block has at most 16 MB
static const uint32_t BLOCK = 128 * 1024;
static const int SCAN = 10 * 1000, PING = 60 * 1000, SILENCE = 200 * 1000, NOTHING = 6 * 1000; // ms
static const int DISCOVERY = 21027;
enum { CLUSTER, INDEX, UPDATE, REQUEST, RESPONSE, PROGRESS, PINGED, CLOSE };

static int64_t now() // ms; only differences count
{
	struct timespec t;
	clock_gettime(CLOCK_MONOTONIC, &t);
	return (int64_t) t.tv_sec * 1000 + t.tv_nsec / 1000000;
}

static Bytes sha(const Bytes &data)
{
	unsigned char out[32];
	SHA256((const unsigned char *) data.data(), data.size(), out);
	return Bytes((char *) out, 32);
}

static Bytes hex(const Bytes &b)
{
	Bytes out;
	for (unsigned char c : b)
		out += "0123456789abcdef"[c >> 4], out += "0123456789abcdef"[c & 15];
	return out;
}

static Bytes unhex(const Bytes &t)
{
	Bytes out;
	for (size_t i = 0; i + 1 < t.size(); i += 2)
		out += (char) strtoul(t.substr(i, 2).c_str(), nullptr, 16);
	return out;
}

// Files --------------------------------------------------------------------------------------------------------------------------------------

static bool stated(const Bytes &path, struct stat &s) { return stat(path.c_str(), &s) == 0; }

static uint64_t nanos(const struct stat &s)
{
#ifdef __vita__
	(void) s;
	return 0;
#else
	return s.st_mtim.tv_nsec;
#endif
}

static bool write(const Bytes &path, const Bytes &data)
{
	FILE *f = fopen(path.c_str(), "wb");
	if (!f)
		return false;
	bool fine = fwrite(data.data(), 1, data.size(), f) == data.size();
	return fclose(f) == 0 && fine;
}

static bool read(const Bytes &path, Bytes &data)
{
	FILE *f = fopen(path.c_str(), "rb");
	if (!f)
		return false;
	char part[16384];
	data.clear();
	for (size_t n; (n = fread(part, 1, sizeof(part), f)) > 0;)
		data.append(part, n);
	bool fine = !ferror(f);
	fclose(f);
	return fine;
}

// Not every system lets a file take the place of another at once: rename() on the PS Vita removes the old one first. For the moment without one
// the new file waits under `aside`, where the next scan() finds it, so that a console that goes off just then deletes nothing.
static const Bytes HIDDEN = ".syncthing.", WAITS = ".new";

static bool replace(const Bytes &from, const Bytes &to, const Bytes &aside)
{
#ifndef __vita__
	if (rename(from.c_str(), to.c_str()) == 0)
		return true;
#endif
	if (rename(from.c_str(), aside.c_str()) != 0)
		return false;
	remove(to.c_str());
	return rename(aside.c_str(), to.c_str()) == 0;
}

static bool names(const Bytes &dir, std::vector<Bytes> &out)
{
	DIR *d = opendir(dir.c_str());
	if (!d)
		return false;
	errno = 0;
	while (struct dirent *e = readdir(d))
		out.push_back(e->d_name);
	bool fine = errno == 0;
	closedir(d);
	return fine;
}

bool Folder::fits(const Bytes &name)
{
	if (name.empty() || name.size() > 200 || name[0] == '.' || name[0] == '~' || name[name.size() - 1] == '.' || name[name.size() - 1] == ' ')
		return false;
	for (unsigned char c : name)
		if (c < 32 || strchr("/\\:*?\"<>|", c))
			return false;
	return true;
}

bool Folder::same(const Bytes &name, const File &f) const
{
	struct stat s;
	if (!stated(path(name), s))
		return f.deleted;
	return !f.deleted && S_ISREG(s.st_mode) && (uint64_t) s.st_size == f.size && (uint64_t) s.st_mtime == f.seconds && nanos(s) == f.nanos;
}

bool Folder::place(const Bytes &temporary, const Bytes &name) { return replace(temporary, path(name), path(HIDDEN + name + WAITS)); }

Bytes Folder::conflict(const Bytes &name) const
{
	size_t dot = name.rfind('.');
	if (dot == Bytes::npos)
		dot = name.size();
	time_t t = time(nullptr);
	char when[32];
	struct stat s;
	for (;; t++)
	{
		strftime(when, sizeof(when), ".sync-conflict-%Y%m%d-%H%M%S", localtime(&t));
		Bytes out = name.substr(0, dot) + when + name.substr(dot);
		if (!stated(path(out), s))
			return out;
	}
}

// A line for each file: name, size, seconds, nanos, deleted, by, size of a block, version, blocks; with tabs between them
bool Folder::save()
{
	Bytes out = "dgms-sync 1\n";
	char part[160];
	for (const auto &e : files)
	{
		const File &f = e.second;
		snprintf(part, sizeof(part), "\t%llu\t%llu\t%llu\t%d\t%llu\t%u\t", (unsigned long long) f.size, (unsigned long long) f.seconds,
			(unsigned long long) f.nanos, f.deleted, (unsigned long long) f.by, f.block);
		out += e.first + part;
		for (const auto &c : f.version)
		{
			snprintf(part, sizeof(part), "%llu:%llu ", (unsigned long long) c.first, (unsigned long long) c.second);
			out += part;
		}
		out += "\t";
		for (const Bytes &b : f.blocks)
			out += hex(b);
		out += "\n";
	}
	return write(list + ".tmp", out) && replace(list + ".tmp", list, list + WAITS);
}

bool Folder::load()
{
	struct stat s;
	if (!stated(list, s) && stated(list + WAITS, s))
		rename((list + WAITS).c_str(), list.c_str());
	Bytes text;
	if (!read(list, text) || text.compare(0, 12, "dgms-sync 1\n") != 0)
		return !stated(list, s); // none yet
	for (size_t at = 12, end; (end = text.find('\n', at)) != Bytes::npos; at = end + 1)
	{
		std::vector<Bytes> v(1);
		for (size_t i = at; i < end; i++)
			if (text[i] == '\t')
				v.push_back("");
			else
				v.back() += text[i];
		if (v.size() != 9)
			return false;
		File f;
		auto number = [&](int i) { return strtoull(v[i].c_str(), nullptr, 10); };
		f.size = number(1), f.seconds = number(2), f.nanos = number(3), f.deleted = number(4) != 0, f.by = number(5), f.block = (uint32_t) number(6);
		for (const char *c = v[7].c_str(); *c;)
		{
			char *to;
			uint64_t id = strtoull(c, &to, 10);
			if (*to != ':')
				return false;
			uint64_t count = strtoull(to + 1, &to, 10);
			f.version.push_back(std::make_pair(id, count));
			c = *to ? to + 1 : to;
		}
		for (size_t i = 0; i < v[8].size(); i += 64)
			f.blocks.push_back(unhex(v[8].substr(i, 64)));
		files[v[0]] = f;
	}
	return true;
}

bool Folder::scan(bool &any, Bytes &why)
{
	any = false;
	if (!loaded && !load())
	{
		why = "the list of files is damaged: " + list;
		return false;
	}
	loaded = true;
	// Without this mark the folder is not the one we know, a memory card is missing for example. All files would count as deleted, everywhere.
	struct stat s;
	Bytes mark = path(".stfolder");
	if (!stated(mark, s))
	{
		if (!files.empty())
		{
			why = "the folder is not the one of last time, .stfolder is missing: " + dir;
			return false;
		}
		mkdir(dir.c_str(), 0777);
		if (mkdir(mark.c_str(), 0777) != 0)
		{
			why = "can't write to the folder " + dir;
			return false;
		}
	}
	std::vector<Bytes> here;
	if (!names(dir, here))
	{
		why = "can't read the folder " + dir;
		return false;
	}
	bool back = false;
	for (const Bytes &n : here) // see replace()
		if (n.size() > HIDDEN.size() + WAITS.size() && n.compare(0, HIDDEN.size(), HIDDEN) == 0)
		{
			if (n.compare(n.size() - WAITS.size(), WAITS.size(), WAITS) == 0)
			{
				Bytes to = path(n.substr(HIDDEN.size(), n.size() - HIDDEN.size() - WAITS.size()));
				remove(to.c_str());
				back = rename(path(n).c_str(), to.c_str()) == 0 || back;
			}
			else
				remove(path(n).c_str());
		}
	if (back)
	{
		here.clear();
		names(dir, here);
	}
	std::set<Bytes> found;
	uint64_t clock = (uint64_t) time(nullptr);
	for (const Bytes &n : here)
	{
		if (!fits(n) || !stated(path(n), s) || !S_ISREG(s.st_mode))
			continue;
		found.insert(n);
		auto old = files.find(n);
		if (old != files.end() && same(n, old->second))
			continue;
		File f;
		Bytes data;
		FILE *in = fopen(path(n).c_str(), "rb");
		if (!in)
			continue;
		std::vector<char> part(BLOCK);
		for (size_t got; (got = fread(part.data(), 1, part.size(), in)) > 0;)
		{
			f.size += got;
			f.blocks.push_back(sha(Bytes(part.data(), got)));
		}
		bool fine = !ferror(in);
		fclose(in);
		if (!fine || f.size != (uint64_t) s.st_size)
			continue; // it is being written: next time
		if (f.blocks.empty())
			f.blocks.push_back(sha(""));
		f.seconds = (uint64_t) s.st_mtime;
		f.nanos = nanos(s);
		if (old != files.end())
		{
			f.version = old->second.version;
			if (!old->second.deleted && old->second.block == f.block && old->second.blocks == f.blocks)
			{
				old->second.seconds = f.seconds, old->second.nanos = f.nanos; // only its time
				any = true;
				continue;
			}
		}
		f.by = self;
		f.version = changed(f.version, self, clock);
		files[n] = f;
		any = true;
	}
	for (auto &e : files)
		if (!e.second.deleted && !found.count(e.first) && !stated(path(e.first), s))
		{
			File f;
			f.deleted = true;
			f.by = self;
			f.seconds = clock;
			f.version = changed(e.second.version, self, clock);
			e.second = f;
			any = true;
		}
	if (any && !save())
	{
		why = "can't write " + list;
		return false;
	}
	return true;
}

// The device ---------------------------------------------------------------------------------------------------------------------------------

Client::Client(const Bytes &home, const Bytes &name) : home(home), name(name) {}

Client::~Client() { SSL_CTX_free(context); }

static Bytes broken(const char *what)
{
	char text[160] = "";
	if (unsigned long e = ERR_get_error())
		ERR_error_string_n(e, text, sizeof(text));
	return Bytes(what) + (*text ? ": " : "") + text;
}

// The same kind of certificate as Syncthing makes. Nobody looks at its dates, and the clock here may be wrong.
bool Client::key(Bytes &why)
{
	EVP_PKEY *key = nullptr;
	EVP_PKEY_CTX *make = EVP_PKEY_CTX_new_id(EVP_PKEY_ED25519, nullptr);
	bool fine = make && EVP_PKEY_keygen_init(make) == 1 && EVP_PKEY_keygen(make, &key) == 1;
	EVP_PKEY_CTX_free(make);
	X509 *cert = X509_new();
	uint64_t serial = 0;
	fine = fine && cert && RAND_bytes((unsigned char *) &serial, sizeof(serial)) == 1;
	if (fine)
	{
		X509_set_version(cert, 2);
		ASN1_INTEGER_set_uint64(X509_get_serialNumber(cert), serial >> 1);
		ASN1_TIME_set_string(X509_getm_notBefore(cert), "20200101000000Z");
		ASN1_TIME_set_string(X509_getm_notAfter(cert), "20491231000000Z");
		X509_NAME *who = X509_get_subject_name(cert);
		X509_NAME_add_entry_by_txt(who, "O", MBSTRING_ASC, (const unsigned char *) "Syncthing", -1, -1, 0);
		X509_NAME_add_entry_by_txt(who, "CN", MBSTRING_ASC, (const unsigned char *) "syncthing", -1, -1, 0);
		X509_set_issuer_name(cert, who);
		X509_set_pubkey(cert, key);
		const int kinds[] = {NID_subject_alt_name, NID_key_usage, NID_ext_key_usage, NID_basic_constraints};
		const char *values[] = {"DNS:syncthing", "critical,digitalSignature,keyEncipherment", "serverAuth,clientAuth", "critical,CA:FALSE"};
		for (int i = 0; i < 4; i++)
			if (X509_EXTENSION *e = X509V3_EXT_conf_nid(nullptr, nullptr, kinds[i], (char *) values[i]))
			{
				X509_add_ext(cert, e, -1);
				X509_EXTENSION_free(e);
			}
		fine = X509_sign(cert, key, nullptr) > 0;
	}
	if (fine) // both in one file, so that there is never one without the other
	{
		BIO *out = BIO_new(BIO_s_mem());
		char *text;
		fine = PEM_write_bio_X509(out, cert) == 1 && PEM_write_bio_PrivateKey(out, key, nullptr, nullptr, 0, nullptr, nullptr) == 1;
		long size = BIO_get_mem_data(out, &text);
		Bytes path = home + "/device.pem";
		int f = fine ? open((path + ".tmp").c_str(), O_WRONLY | O_CREAT | O_TRUNC, 0600) : -1;
		fine = f >= 0 && ::write(f, text, size) == size;
		if (f >= 0)
			fine = close(f) == 0 && fine;
		fine = fine && rename((path + ".tmp").c_str(), path.c_str()) == 0;
		BIO_free(out);
	}
	X509_free(cert);
	EVP_PKEY_free(key);
	if (!fine)
		why = broken("no key for this device could be made");
	return fine;
}

bool Client::ready(Bytes &why)
{
	if (context)
		return true;
	struct stat s;
	Bytes path = home + "/device.pem";
	mkdir(home.c_str(), 0777);
	if (!stated(path, s) && !key(why))
		return false;
	SSL_CTX *c = SSL_CTX_new(TLS_client_method());
	if (!c || SSL_CTX_set_min_proto_version(c, TLS1_3_VERSION) != 1 || SSL_CTX_use_certificate_file(c, path.c_str(), SSL_FILETYPE_PEM) != 1
		|| SSL_CTX_use_PrivateKey_file(c, path.c_str(), SSL_FILETYPE_PEM) != 1
		|| SSL_CTX_set_alpn_protos(c, (const unsigned char *) "\7bep/1.0", 8) != 0)
	{
		why = broken("the key of this device can't be used");
		SSL_CTX_free(c);
		return false;
	}
	// Nobody vouches for these certificates. Who it is follows from the certificate itself, see run().
	SSL_CTX_set_verify(c, SSL_VERIFY_NONE, nullptr);
	SSL_CTX_set_mode(c, SSL_MODE_ENABLE_PARTIAL_WRITE | SSL_MODE_ACCEPT_MOVING_WRITE_BUFFER);
	unsigned char *der = nullptr;
	int size = i2d_X509(SSL_CTX_get0_certificate(c), &der);
	own = sha(Bytes((char *) der, size));
	OPENSSL_free(der);
	context = c;
	return true;
}

// Whether something can be read (or written) within so many ms
static bool wait(int s, bool writing, int milliseconds)
{
	fd_set set;
	FD_ZERO(&set);
	FD_SET(s, &set);
	struct timeval t;
	t.tv_sec = milliseconds / 1000;
	t.tv_usec = milliseconds % 1000 * 1000;
	return select(s + 1, writing ? nullptr : &set, writing ? &set : nullptr, nullptr, &t) > 0;
}

std::vector<Device> Client::look(int milliseconds, const std::function<bool()> &stop)
{
	std::vector<Device> out;
	int s = socket(AF_INET, SOCK_DGRAM, 0), on = 1;
	if (s < 0)
		return out;
	setsockopt(s, SOL_SOCKET, SO_REUSEADDR, &on, sizeof(on));
	setsockopt(s, SOL_SOCKET, SO_BROADCAST, &on, sizeof(on));
	struct sockaddr_in to;
	memset(&to, 0, sizeof(to));
	to.sin_family = AF_INET;
	to.sin_port = htons(DISCOVERY);
	if (bind(s, (struct sockaddr *) &to, sizeof(to)) == 0)
	{
		// Whoever hears of a new device says at once that it is there, too. A new number each time makes us new. No address: nobody can call us.
		uint32_t instance = 0;
		RAND_bytes((unsigned char *) &instance, sizeof(instance));
		Out m;
		m.bytes(1, own);
		m.number(3, instance | 1u);
		Bytes packet = be32(MAGIC) + m.data;
		to.sin_addr.s_addr = 0xffffffff;
		int64_t end = now() + milliseconds, again = 0;
		for (int64_t t; (t = now()) < end && !(stop && stop());)
		{
			if (t >= again)
			{
				sendto(s, packet.data(), packet.size(), 0, (struct sockaddr *) &to, sizeof(to));
				again = t + 3000;
			}
			if (!wait(s, false, 200))
				continue;
			char buffer[4096];
			struct sockaddr_in from;
			socklen_t length = sizeof(from);
			int n = (int) recvfrom(s, buffer, sizeof(buffer), 0, (struct sockaddr *) &from, &length);
			if (n < 4 || readBe(buffer, 4) != MAGIC)
				continue;
			Device d;
			d.port = 0;
			d.host = inet_ntoa(from.sin_addr);
			for (In in(buffer + 4, n - 4); in.next();)
				if (in.field == 1)
					d.id = in.bytes();
				else if (in.field == 2)
				{
					Bytes a = in.bytes(); // tcp://0.0.0.0:22000 means where the packet came from; the others are its networks, quic:// or relays
					size_t colon = a.rfind(':');
					if (a.compare(0, 3, "tcp") == 0 && colon != Bytes::npos && (!d.port || a.find(d.host) != Bytes::npos))
						d.port = atoi(a.c_str() + colon + 1);
				}
			bool known = d.id.size() != 32 || d.id == own || d.port <= 0 || d.port > 65535;
			for (const Device &o : out)
				known = known || o.id == d.id;
			if (!known)
				out.push_back(d);
		}
	}
	close(s);
	return out;
}

// A connection -------------------------------------------------------------------------------------------------------------------------------

struct Client::Link
{
	Client &c;
	Folder folder;
	Bytes name; // of the folder, for the other side
	int s = -1;
	SSL *ssl = nullptr;
	Bytes in;
	int64_t heard = 0, spoke = 0;
	int64_t moved = 0, since = 0; // when something other than a sign of life came, and when the folder was shared
	Bytes why;
	bool lost = false, failed = false, asked = false, shared = false, indexed = false, closed = false;
	uint64_t sequence = 0;
	std::map<Bytes, File> theirs;
	std::map<Bytes, uint64_t> sent; // sequence with which a file was told last
	std::set<Bytes> wanted, refused;
	// What is being fetched
	Bytes file, part;
	File target;
	FILE *out = nullptr;
	size_t block = 0;
	uint64_t number = 0;

	Link(Client &c, const Bytes &name, const Bytes &dir, const Bytes &list) : c(c), folder(dir, list, idShort(c.own)), name(name) {}

	~Link()
	{
		drop();
		SSL_free(ssl);
		if (s >= 0)
			close(s);
	}

	void drop()
	{
		if (out)
			fclose(out);
		if (!part.empty())
			remove(part.c_str());
		out = nullptr;
		part.clear();
		file.clear();
	}

	bool gone(const Bytes &text)
	{
		if (!lost)
			why = text;
		lost = true;
		return false;
	}

	bool wrong(const Bytes &text)
	{
		failed = true;
		return gone(text);
	}

	bool call(const Device &to, const std::function<bool()> &stop)
	{
		char port[8];
		snprintf(port, sizeof(port), "%d", to.port);
		struct addrinfo hint, *found = nullptr;
		memset(&hint, 0, sizeof(hint));
		hint.ai_family = AF_INET;
		hint.ai_socktype = SOCK_STREAM;
		if (getaddrinfo(to.host.c_str(), port, &hint, &found) != 0 || !found)
			return gone("no such address: " + to.host);
		s = socket(AF_INET, SOCK_STREAM, 0);
		int on = 1;
		setsockopt(s, IPPROTO_TCP, TCP_NODELAY, &on, sizeof(on));
#ifdef SO_NONBLOCK // the PS Vita
		setsockopt(s, SOL_SOCKET, SO_NONBLOCK, &on, sizeof(on));
#endif
		fcntl(s, F_SETFL, fcntl(s, F_GETFL, 0) | O_NONBLOCK);
		connect(s, found->ai_addr, found->ai_addrlen);
		freeaddrinfo(found);
		int64_t end = now() + 10000;
		while (!wait(s, true, 200))
			if (now() > end || (stop && stop()))
				return gone("no answer");
		int error = 0;
		socklen_t size = sizeof(error);
		if (getsockopt(s, SOL_SOCKET, SO_ERROR, &error, &size) != 0 || error)
			return gone(Bytes("no connection: ") + strerror(error));
		ssl = SSL_new(c.context);
		SSL_set_fd(ssl, s);
		for (end = now() + 20000;;)
		{
			ERR_clear_error();
			int r = SSL_connect(ssl);
			if (r == 1)
				return true;
			int e = SSL_get_error(ssl, r);
			if (e != SSL_ERROR_WANT_READ && e != SSL_ERROR_WANT_WRITE)
				return gone(broken("this is no Syncthing"));
			wait(s, e == SSL_ERROR_WANT_WRITE, 200);
			if (now() > end || (stop && stop()))
				return gone("no answer");
		}
	}

	Bytes who()
	{
		X509 *cert = SSL_get_peer_certificate(ssl);
		unsigned char *der = nullptr;
		int size = cert ? i2d_X509(cert, &der) : 0;
		Bytes id = size > 0 ? sha(Bytes((char *) der, size)) : Bytes();
		OPENSSL_free(der);
		X509_free(cert);
		return id;
	}

	bool put(const Bytes &data)
	{
		int64_t end = now() + 30000;
		for (size_t at = 0; at < data.size() && !lost;)
		{
			ERR_clear_error();
			int n = SSL_write(ssl, data.data() + at, (int) std::min(data.size() - at, (size_t) 16384));
			if (n > 0)
			{
				at += n;
				end = now() + 30000;
				continue;
			}
			int e = SSL_get_error(ssl, n);
			if ((e != SSL_ERROR_WANT_READ && e != SSL_ERROR_WANT_WRITE) || now() > end)
				return gone("the connection broke");
			wait(s, e == SSL_ERROR_WANT_WRITE, 200);
		}
		spoke = now();
		return !lost;
	}

	bool send(int kind, const Out &m)
	{
		Out head;
		head.number(1, kind);
		return put(be16((uint32_t) head.data.size()) + head.data + be32((uint32_t) m.data.size()) + m.data);
	}

	// Takes what has come in, waiting at most so long for it
	void hear(int milliseconds)
	{
		if (!SSL_pending(ssl))
			wait(s, false, milliseconds);
		char part[16384];
		for (int i = 0; i < 64 && !lost; i++)
		{
			ERR_clear_error();
			int n = SSL_read(ssl, part, sizeof(part));
			if (n > 0)
			{
				in.append(part, n);
				heard = now();
				continue;
			}
			int e = SSL_get_error(ssl, n);
			if (e != SSL_ERROR_WANT_READ && e != SSL_ERROR_WANT_WRITE)
				closed = true, gone("the connection was closed");
			break;
		}
	}

	bool hello(const std::function<bool()> &stop)
	{
		Out m;
		m.bytes(1, c.name);
		m.bytes(2, "dgms-sync");
		m.bytes(3, "v1");
		m.number(5, (uint64_t) time(nullptr) * 1000000000u);
		if (!put(be32(MAGIC) + be16((uint32_t) m.data.size()) + m.data))
			return false;
		for (int64_t end = now() + 20000;;)
		{
			if (in.size() >= 4 && readBe(in.data(), 4) != MAGIC)
				return gone("its Syncthing speaks another version");
			if (in.size() >= 6 && in.size() >= 6 + readBe(in.data() + 4, 2))
			{
				in.erase(0, 6 + readBe(in.data() + 4, 2));
				return true;
			}
			if (lost || now() > end || (stop && stop()))
				return gone("no answer");
			hear(200);
		}
	}

	// Both devices of the folder. An index id of its own for each connection: so each side tells all it has, and nothing has to be remembered.
	void cluster(const Bytes &other)
	{
		Out f, me, you, all;
		uint64_t id = 0;
		RAND_bytes((unsigned char *) &id, sizeof(id));
		me.bytes(1, c.own);
		me.bytes(2, c.name);
		me.number(6, folder.files.size());
		me.number(8, id | 1);
		you.bytes(1, other);
		f.bytes(1, name);
		f.message(16, me);
		f.message(16, you);
		all.message(1, f);
		send(CLUSTER, all);
	}

	static Out line(const Bytes &name, const File &f, uint64_t sequence)
	{
		Out m, versions;
		m.bytes(1, name);
		m.number(3, f.deleted ? 0 : f.size);
		m.number(5, f.seconds);
		m.number(11, f.nanos);
		m.number(12, f.by);
		m.number(6, f.deleted);
		m.number(8, 1); // no permissions
		m.number(13, f.block);
		for (const auto &c : f.version)
		{
			Out v;
			v.number(1, c.first);
			v.number(2, c.second);
			versions.message(1, v);
		}
		m.message(9, versions);
		m.number(10, sequence);
		if (!f.deleted)
		{
			uint64_t at = 0;
			Bytes all;
			for (const Bytes &hash : f.blocks)
			{
				Out b;
				b.number(1, at);
				b.number(2, std::min((uint64_t) f.block, f.size - at));
				b.bytes(3, hash);
				m.message(16, b);
				all += hash;
				at += f.block;
			}
			m.bytes(18, sha(all));
		}
		return m;
	}

	// Tells the other side of all files, or of these
	void tell(const std::set<Bytes> *only)
	{
		uint64_t before = sequence;
		Out m;
		m.bytes(1, name);
		auto one = [&](const Bytes &n) { m.message(2, line(n, folder.files[n], ++sequence)); };
		if (only)
			for (const Bytes &n : *only)
				one(n);
		else
			for (const auto &e : folder.files)
				one(e.first);
		m.number(3, sequence);
		if (only)
			m.number(4, before);
		send(only ? UPDATE : INDEX, m);
	}

	bool look()
	{
		std::map<Bytes, File> before = folder.files;
		bool any;
		Bytes text;
		if (!folder.scan(any, text))
			return wrong(text);
		if (any && indexed)
		{
			std::set<Bytes> changed;
			for (const auto &e : folder.files)
			{
				auto old = before.find(e.first);
				if (old == before.end() || old->second.version != e.second.version || old->second.seconds != e.second.seconds)
					changed.insert(e.first);
			}
			tell(&changed);
			for (const Bytes &n : changed)
				judge(n);
		}
		return true;
	}

	static File understand(In in, Bytes &name, uint64_t &kind)
	{
		File f;
		kind = 0;
		f.block = 0;
		while (in.next())
			switch (in.field)
			{
			case 1: name = in.bytes(); break;
			case 2: kind = in.number; break;
			case 3: f.size = in.number; break;
			case 5: f.seconds = in.number; break;
			case 6: f.deleted = in.number != 0; break;
			case 7: f.invalid = in.number != 0; break;
			case 9:
				for (In v = in.message(); v.next();)
				{
					std::pair<uint64_t, uint64_t> count(0, 0);
					for (In k = v.message(); k.next();)
						(k.field == 1 ? count.first : count.second) = k.number;
					f.version.push_back(count);
				}
				std::sort(f.version.begin(), f.version.end());
				break;
			case 11: f.nanos = in.number; break;
			case 12: f.by = in.number; break;
			case 13: f.block = (uint32_t) in.number; break;
			case 16:
			{
				Bytes hash;
				for (In b = in.message(); b.next();)
					if (b.field == 3)
						hash = b.bytes();
				f.blocks.push_back(hash);
				break;
			}
			}
		if (!f.block)
			f.block = BLOCK;
		if (in.bad)
			name.clear();
		return f;
	}

	// Is there something to do about this file? The other side does the same with what we tell it.
	void judge(const Bytes &n)
	{
		wanted.erase(n);
		auto it = theirs.find(n);
		if (it == theirs.end() || it->second.invalid)
			return;
		const File &t = it->second;
		auto ours = folder.files.find(n);
		if (ours == folder.files.end() ? !t.deleted : compare(t.version, ours->second.version) == NEWER)
			wanted.insert(n);
		else if (ours != folder.files.end() && compare(t.version, ours->second.version) == APART)
			wanted.insert(n);
	}

	void index(In m, bool all)
	{
		std::vector<Bytes> fresh;
		std::vector<std::pair<Bytes, File>> files;
		Bytes of;
		while (m.next())
			if (m.field == 1)
				of = m.bytes();
			else if (m.field == 2)
			{
				Bytes n;
				uint64_t kind;
				File f = understand(m.message(), n, kind);
				uint64_t parts = f.size ? (f.size + f.block - 1) / f.block : 1;
				bool right = f.block >= BLOCK && f.block <= 128 * BLOCK && !(f.block & (f.block - 1));
				if (kind != 0 || !Folder::fits(n) || f.size > c.largest || (!f.deleted && !f.invalid && (!right || f.blocks.size() != parts)))
					continue;
				files.push_back(std::make_pair(n, f));
			}
		if (of != name)
			return;
		if (m.bad)
		{
			gone("an answer was damaged");
			return;
		}
		if (all)
			theirs.clear(), wanted.clear();
		for (const auto &e : files)
		{
			theirs[e.first] = e.second;
			refused.erase(e.first);
			judge(e.first);
		}
		asked = true;
	}

	void answer(In m)
	{
		uint64_t id = 0, at = 0, size = 0;
		Bytes of, n, data;
		while (m.next())
			switch (m.field)
			{
			case 1: id = m.number; break;
			case 2: of = m.bytes(); break;
			case 3: n = m.bytes(); break;
			case 4: at = m.number; break;
			case 5: size = m.number; break;
			}
		auto f = folder.files.find(n);
		int code = 2; // no such file
		// Only what we have told of, and only as we know it
		if (shared && of == name && f != folder.files.end() && !f->second.deleted && size <= 128 * BLOCK && at <= f->second.size
			&& size <= f->second.size - at && folder.same(n, f->second))
			if (FILE *in = fopen(folder.path(n).c_str(), "rb"))
			{
				data.resize((size_t) size);
				code = fseek(in, (long) at, SEEK_SET) == 0 && fread(&data[0], 1, data.size(), in) == data.size() ? 0 : 1;
				fclose(in);
				if (code)
					data.clear();
			}
		Out r;
		r.number(1, id);
		r.bytes(2, data);
		r.number(3, code);
		send(RESPONSE, r);
	}

	void cluster(In m)
	{
		Bytes other = who();
		bool found = false, empty = false;
		while (m.next())
			if (m.field == 1)
			{
				Bytes id;
				uint64_t stopped = 0;
				bool nothing = false; // it has never had a file there
				for (In f = m.message(); f.next();)
					if (f.field == 1)
						id = f.bytes();
					else if (f.field == 7)
						stopped = f.number;
					else if (f.field == 16)
					{
						Bytes device;
						uint64_t sequence = 0;
						for (In d = f.message(); d.next();)
							if (d.field == 1)
								device = d.bytes();
							else if (d.field == 6)
								sequence = d.number;
						nothing = nothing || (device == other && !sequence);
					}
				if (id == name && !stopped)
					found = true, empty = nothing;
			}
		if (found && !shared)
		{
			shared = true;
			since = now();
			asked = asked || empty; // Syncthing sends no list then
			tell(nullptr);
			indexed = true;
			if (c.said)
				c.said("shared", name);
		}
		shared = found;
	}

	// The next message, if it is complete
	bool message()
	{
		if (lost || in.size() < 2)
			return false;
		size_t head = readBe(in.data(), 2);
		if (in.size() < head + 6)
			return false;
		size_t size = readBe(in.data() + 2 + head, 4);
		if (size > LONGEST)
			return gone("a message is too large");
		if (in.size() < head + 6 + size)
			return false;
		uint64_t kind = 0, packed = 0;
		for (In h(in.data() + 2, head); h.next();)
			if (h.field == 1)
				kind = h.number;
			else if (h.field == 2)
				packed = h.number;
		Bytes body = in.substr(head + 6, size);
		in.erase(0, head + 6 + size);
		if (packed)
		{
			Bytes plain;
			if (body.size() < 4 || readBe(body.data(), 4) > LONGEST || !unlz4(body.data() + 4, body.size() - 4, readBe(body.data(), 4), plain))
				return gone("an answer was damaged");
			body.swap(plain);
		}
		if (kind != PINGED)
			moved = now();
		In m(body);
		switch (kind)
		{
		case CLUSTER: cluster(m); break;
		case INDEX: index(m, true); break;
		case UPDATE: index(m, false); break;
		case REQUEST: answer(m); break;
		case RESPONSE: got(m); break;
		case CLOSE:
			while (m.next())
				if (m.field == 1)
					gone("it said: " + m.bytes());
			gone("it hung up");
			break;
		}
		return !lost;
	}

	void ask()
	{
		Out m;
		m.number(1, ++number);
		m.bytes(2, name);
		m.bytes(3, file);
		uint64_t at = (uint64_t) block * target.block;
		m.number(4, at);
		m.number(5, std::min((uint64_t) target.block, target.size - at));
		m.bytes(6, target.blocks[block]);
		m.number(9, block);
		send(REQUEST, m);
	}

	void refuse()
	{
		refused.insert(file); // until the other side tells of it again
		wanted.erase(file);
		drop();
	}

	void got(In m)
	{
		uint64_t id = 0, code = 0;
		Bytes data;
		while (m.next())
			if (m.field == 1)
				id = m.number;
			else if (m.field == 2)
				data = m.bytes();
			else if (m.field == 3)
				code = m.number;
		if (file.empty() || id != number)
			return;
		if (code || sha(data) != target.blocks[block])
			return refuse();
		if (fwrite(data.data(), 1, data.size(), out) != data.size())
		{
			wrong("can't write to the folder, is it full?");
			return;
		}
		if (++block < target.blocks.size())
			return ask();
		bool fine = fclose(out) == 0;
		out = nullptr;
		if (!fine)
		{
			wrong("can't write to the folder, is it full?");
			return;
		}
		struct timeval t[2];
		t[0].tv_sec = t[1].tv_sec = (time_t) target.seconds;
		t[0].tv_usec = t[1].tv_usec = (long) target.nanos / 1000;
		utimes(part.c_str(), t);
		finish();
	}

	// The new state of a file takes its place, unless it was changed here meanwhile.
	void finish()
	{
		Bytes n = file;
		auto ours = folder.files.find(n);
		bool had = ours != folder.files.end() && !ours->second.deleted, still = theirs.count(n) && theirs[n].version == target.version;
		struct stat s;
		if (!still || (ours == folder.files.end() ? stated(folder.path(n), s) : !folder.same(n, ours->second)))
		{
			drop();
			c.due = 0; // looked at anew first
			return;
		}
		bool apart = ours != folder.files.end() && compare(target.version, ours->second.version) == APART;
		bool equal = had && !target.deleted && ours->second.blocks == target.blocks && ours->second.block == target.block;
		File f = target;
		if (ours != folder.files.end())
			f.version = merge(target.version, ours->second.version);
		if (apart && had && target.deleted)
		{
			// Deleted there, changed here: it stays
			f = ours->second;
			f.version = changed(merge(target.version, ours->second.version), folder.self, 0);
		}
		else if (equal && part.empty())
			f.seconds = ours->second.seconds, f.nanos = ours->second.nanos;
		else
		{
			if (apart && had && !equal)
			{
				Bytes copy = folder.conflict(n);
				if (rename(folder.path(n).c_str(), folder.path(copy).c_str()) != 0)
				{
					wrong("can't write to the folder " + folder.dir);
					return;
				}
				if (c.said)
					c.said("conflict", copy);
				c.due = 0; // it is a new file
			}
			bool fine = target.deleted ? !had || remove(folder.path(n).c_str()) == 0 : folder.place(part, n);
			if (!fine)
			{
				wrong("can't write to the folder " + folder.dir);
				return;
			}
			part.clear();
			if (!target.deleted && stated(folder.path(n), s))
				f.seconds = (uint64_t) s.st_mtime, f.nanos = nanos(s);
			if (c.said && (had || !target.deleted))
				c.said(target.deleted ? "removed" : "got", n);
		}
		folder.files[n] = f;
		if (!folder.save())
		{
			wrong("can't write " + folder.list);
			return;
		}
		wanted.erase(n);
		drop();
		std::set<Bytes> one;
		one.insert(n);
		tell(&one);
	}

	// Which of two that were changed apart stays: as in Syncthing the later one, so that both sides choose the same
	static bool wins(const File &t, const File &o)
	{
		if (t.seconds != o.seconds)
			return t.seconds > o.seconds;
		if (t.nanos != o.nanos)
			return t.nanos > o.nanos;
		for (size_t i = 0;; i++) // the first difference, as Vector.Compare does
		{
			if (i >= t.version.size())
				return false;
			if (i >= o.version.size())
				return true;
			if (t.version[i].first != o.version[i].first)
				return t.version[i].first < o.version[i].first;
			if (t.version[i].second != o.version[i].second)
				return t.version[i].second > o.version[i].second;
		}
	}

	void next()
	{
		while (file.empty() && !wanted.empty() && !lost)
		{
			file = *wanted.begin();
			target = theirs[file];
			auto ours = folder.files.find(file);
			bool there = ours != folder.files.end() && !ours->second.deleted;
			bool apart = ours != folder.files.end() && compare(target.version, ours->second.version) == APART;
			if (apart && there && !target.deleted && ours->second.blocks != target.blocks && !wins(target, ours->second))
			{
				wanted.erase(file); // the other side takes ours
				drop();
				continue;
			}
			bool equal = there && !target.deleted && ours->second.blocks == target.blocks && ours->second.block == target.block;
			if (target.deleted || equal)
			{
				finish();
				if (c.due == 0)
					return;
				continue;
			}
			part = folder.path(HIDDEN + file + ".tmp");
			out = fopen(part.c_str(), "wb");
			if (!out)
			{
				wrong("can't write to the folder " + folder.dir);
				return;
			}
			block = 0;
			ask();
		}
	}

	bool same() const
	{
		if (!asked || !indexed || !file.empty() || !wanted.empty())
			return false;
		for (const auto &e : folder.files)
		{
			auto t = theirs.find(e.first);
			if (t == theirs.end() ? !e.second.deleted : compare(t->second.version, e.second.version) != SAME)
				return false;
		}
		return true;
	}
};

Client::End Client::run(const Device &to, const Bytes &name, const Bytes &dir, bool once, Bytes &why, const std::function<bool()> &stop)
{
	if (!ready(why))
		return FAILED;
	Link link(*this, name, dir, home + "/files.txt");
	auto end = [&](End e) {
		why = link.why;
		return link.failed ? FAILED : stop && stop() ? STOPPED : e;
	};
	if (!link.look())
		return end(FAILED);
	if (!link.call(to, stop))
		return end(OFFLINE);
	if (!to.id.empty() && link.who() != to.id)
		return end(WRONG);
	if (!link.hello(stop))
		return end(OFFLINE);
	link.cluster(to.id.empty() ? link.who() : to.id);
	due = now() + SCAN;
	link.moved = now();
	int64_t patience = now() + 15000;
	bool met = false;
	while (!link.lost)
	{
		if (stop && stop())
		{
			Out m;
			m.bytes(1, "closed");
			link.send(CLOSE, m);
			return STOPPED;
		}
		link.hear(once ? 50 : 200);
		while (link.message())
			met = true;
		if (link.lost)
			break;
		int64_t t = now();
		if (!link.shared && t > patience)
			return end(UNSHARED);
		if (t >= due)
		{
			due = t + SCAN;
			if (!link.look())
				break;
		}
		if (link.shared && !link.asked && t - link.since > NOTHING)
			link.asked = true; // all it had was left out of its list, so none came
		if (once && link.shared && t - link.moved > still)
			return end(STUCK);
		if (link.shared && link.asked)
			link.next();
		if (once && link.same())
		{
			Out m;
			m.bytes(1, "done");
			link.send(CLOSE, m);
			return DONE;
		}
		if (t - link.spoke > PING)
			link.send(PINGED, Out());
		if (t - link.heard > SILENCE)
			link.gone("no answer any more");
	}
	// A device that is not known there is hung up on right after the hello.
	return end(!met && link.closed ? STRANGER : OFFLINE);
}

}
