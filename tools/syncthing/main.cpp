// The client (client.h) on the command line, to try it and for tests/syncthing.py:
//   dgms-sync HOME id
//   dgms-sync HOME look [seconds]
//   dgms-sync HOME run ID HOST:PORT FOLDER DIR [once]     ID: of the other device, or - for whoever answers
// HOME: a folder for the key of this device and its list of files.
#include "client.h"
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static volatile sig_atomic_t over = 0;

int main(int count, char **args)
{
	if (count < 3)
		return fprintf(stderr, "dgms-sync HOME id | look [seconds] | run ID HOST:PORT FOLDER DIR [once]\n"), 2;
	signal(SIGINT, [](int) { over = 1; });
	signal(SIGTERM, [](int) { over = 1; });
	signal(SIGPIPE, SIG_IGN);
	setvbuf(stdout, nullptr, _IOLBF, 0);
	syncing::Client client(args[1], "dgms");
	if (const char *still = getenv("DGMS_STILL")) // for the tests
		client.still = atoi(still);
	syncing::Bytes why, what = args[2];
	if (!client.ready(why))
		return fprintf(stderr, "%s\n", why.c_str()), 1;
	auto stop = [] { return over != 0; };
	if (what == "id")
		puts(syncing::idText(client.id()).c_str());
	else if (what == "look")
		for (const auto &d : client.look(1000 * (count > 3 ? atoi(args[3]) : 5), stop))
			printf("%s %s:%d\n", syncing::idText(d.id).c_str(), d.host.c_str(), d.port);
	else if (what == "run" && count > 6)
	{
		syncing::Device to;
		syncing::Bytes at = args[4];
		size_t colon = at.rfind(':');
		if (colon == syncing::Bytes::npos || (strcmp(args[3], "-") && !syncing::idBytes(args[3], to.id)))
			return fprintf(stderr, "this is no device\n"), 2;
		to.host = at.substr(0, colon);
		to.port = atoi(at.c_str() + colon + 1);
		client.said = [](const char *what, const syncing::Bytes &name) { printf("%s %s\n", what, name.c_str()); };
		static const char *const ENDS[] = {"stopped", "done", "offline", "stranger", "unshared", "wrong", "failed", "stuck"};
		syncing::Client::End end = client.run(to, args[5], args[6], count > 7, why, stop);
		printf("= %s %s\n", ENDS[end], why.c_str());
		return end == syncing::Client::DONE || end == syncing::Client::STOPPED ? 0 : 1;
	}
}
