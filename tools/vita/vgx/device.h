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
	struct Target
	{
		vgxTexture *texture = nullptr;
		vgxRenderTarget *vgx = nullptr;
		uint32_t used = 0;
		int msaa = 0;       // 2 or 4 for smooth edges
		bool depth = false; // it has a depth buffer, since somebody wanted one
		bool keeps = false; // its depths are written to memory at the end of each scene, as somebody came back to them
	};
	static const size_t MOST = 40;

	uint32_t now = 2;

	bool start(SceGxmMultisampleMode msaa); // does nothing if it runs already
	void stop();  // when the program ends: the chip must not read memory that is gone
	void setTarget(Target *t, bool depth = false); // null: the screen
	bool isOpen() const { return opened == wanted; }
	// Begins the scene on the target, if it has not begun; true if it did. What is not cleared is as it was
	bool open(bool clear = false, uint32_t rgba = 0, bool clearDepth = false, float depth = 1.0f);
	bool setDepthUse(SceGxmDepthStencilSurface *depths) const; // for the scene that begins now; false if they stay as they are
	void present();  // ends the frame, shows it, begins the next one
	void sync();     // waits until the chip has done all that was drawn; the picture goes on after it

	bool busy(uint32_t used) const { return used + 2 > now; }

	// Memory for the chip: waits for what is about to be freed if there is no room. Throws if there still is none.
	void *alloc(vgxMemType type, size_t size);
	vgxTexture *newTexture(int w, int h, SceGxmTextureFormat format, vgxTexLayout layout, int levels = 1);

	// Freed when the chip has done with it
	void drop(void *memory) { if (memory) dropped.push_back({now, memory, nullptr, nullptr}); }
	void drop(vgxTexture *t, vgxRenderTarget *target = nullptr) { if (t || target) dropped.push_back({now, nullptr, t, target}); }
	void drop(Target &t);

private:
	struct Dropped { uint32_t used; void *memory; vgxTexture *texture; vgxRenderTarget *target; };
	void collect();
	void prepare(Target *t, bool depth);

	std::vector<Dropped> dropped;
	std::vector<Target *> targets; // that have one, the last used at the end
	Target idleTarget;
	vgxRenderTarget *wanted = nullptr, *opened = nullptr, *idle = nullptr;
	Target *target = nullptr; // that is wanted, null for the screen
	bool wantsDepth = false;  // what is drawn there looks at depths
	bool loads = false, stores = false;
	bool running = false;
};

extern Device device;

} // vgx
} // graphics
} // love
