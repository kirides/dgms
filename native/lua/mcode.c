// Where LuaJIT puts what it compiles on ARM: such code has to lie within 16 MB of LuaJIT itself (64 MB with 64 bits), and in an Android app that
// is where the libraries of the system are. LuaJIT then finds room for one piece of 64 KB, and throws everything away each time it is full,
// some hundred times a minute. So the room is kept in this program: it takes no memory until it is used.
#include <sys/mman.h>
#include <pthread.h>
#include <stdint.h>

enum { PIECE = 64 << 10, PIECES = 64 };
static char room[(PIECES + 1) * PIECE];
static unsigned char taken[PIECES];
static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER; // each thread with Lua has a compiler of its own

static char *start(void) { return (char *)(((uintptr_t)room + PIECE - 1) & ~(uintptr_t)(PIECE - 1)); }

static void *codeMap(void *hint, size_t size, int prot, int flags, int file, off_t at)
{
	int n = (int)((size + PIECE - 1) / PIECE), found = -1;
	pthread_mutex_lock(&lock);
	for (int i = 0, free = 0; i < PIECES && found < 0; i++) {
		free = taken[i] ? 0 : free + 1;
		if (free == n) found = i - n + 1;
	}
	if (found >= 0 && mprotect(start() + (size_t)found * PIECE, (size_t)n * PIECE, prot)) found = -1;
	for (int i = 0; found >= 0 && i < n; i++) taken[found + i] = 1;
	pthread_mutex_unlock(&lock);
	return found >= 0 ? start() + (size_t)found * PIECE : mmap(hint, size, prot, flags, file, at);
}

static int codeUnmap(void *p, size_t size)
{
	size_t at = (size_t)((char *)p - start());
	if ((char *)p < start() || at >= (size_t)PIECES * PIECE) return munmap(p, size);
	pthread_mutex_lock(&lock);
	madvise(p, size, MADV_DONTNEED);
	mprotect(p, size, PROT_NONE);
	for (size_t i = at / PIECE; i < (at + size + PIECE - 1) / PIECE; i++) taken[i] = 0;
	pthread_mutex_unlock(&lock);
	return 0;
}

#define mmap codeMap
#define munmap codeUnmap
#include "lj_mcode.c"
