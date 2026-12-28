// What the graphics of LÖVE share on VitaGX (https://github.com/Code-Grub/VitaGX): the open scene, and memory the graphics chip still reads.
#pragma once
#include <stdint.h>
#include <vector>
#include <vgx.h>

namespace love
{
namespace graphics
{
namespace vgx
{

// The chip works on the last two frames while the next one is made. What a frame used is free again when `now` is 2 further on.
struct Device
{
	// To draw into a picture. An app gets 48 render targets, so only the last MOST that were drawn into have one.
	struct Target { vgxTexture *texture = nullptr; vgxRenderTarget *vgx = nullptr; uint32_t used = 0; };
	static const size_t MOST = 40;

	uint32_t now = 2;
	bool wide = false; // a test: L held at the start makes 16-bit pictures into those of 32 bits

	bool start(SceGxmMultisampleMode msaa); // does nothing if it runs already
	void stop();  // when the program ends: the chip must not read memory that is gone
	void setTarget(vgxRenderTarget *t) { wanted = t ? t : vgxGetScreen(); }
	bool isOpen() const { return opened == wanted; }
	bool open(bool clear = false, uint32_t rgba = 0); // begins the scene on the target, if it has not begun; true if it did
	void present();  // ends the frame, shows it, begins the next one
	void sync();     // waits until the chip has done all that was drawn; the picture goes on after it

	bool busy(uint32_t used) const { return used + 2 > now; }

	// Memory for the chip: waits for what is about to be freed if there is no room. Throws if there still is none.
	void *alloc(vgxMemType type, size_t size);
	vgxTexture *newTexture(int w, int h, SceGxmTextureFormat format, vgxTexLayout layout);
	vgxRenderTarget *getTarget(Target *t);

	// Freed when the chip has done with it
	void drop(void *memory) { if (memory) dropped.push_back({now, memory, nullptr, nullptr}); }
	void drop(vgxTexture *t, vgxRenderTarget *target = nullptr) { if (t) dropped.push_back({now, nullptr, t, target}); }
	void drop(Target &t);

private:
	struct Dropped { uint32_t used; void *memory; vgxTexture *texture; vgxRenderTarget *target; };
	void collect();

	std::vector<Dropped> dropped;
	std::vector<Target *> targets; // that have one, the last used at the end
	Target idleTarget;
	vgxRenderTarget *wanted = nullptr, *opened = nullptr, *idle = nullptr;
	bool running = false;
};

extern Device device;

} // vgx
} // graphics
} // love
