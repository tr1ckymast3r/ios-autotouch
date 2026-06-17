// HIDInjector.m — Pure C injection functions (no ObjC dependency)
#include "HIDInjector.h"
#include <IOKit/hid/IOHIDEvent.h>
#include <IOKit/hid/IOHIDEventSystem.h>
#include <IOKit/hid/IOHIDEventTypes.h>
#include <mach/mach_time.h>
#include <unistd.h>

#define SENDER_ID 0x8000000812345678ULL

static IOHIDEventSystemClientRef g_client = NULL;

static void ensure_client(void) {
    if (!g_client) {
        g_client = IOHIDEventSystemClientCreate(kCFAllocatorDefault);
    }
}

static IOHIDEventRef make_touch(int x, int y, uint32_t mask) {
    uint64_t ts = mach_absolute_time();
    IOHIDEventRef ev = IOHIDEventCreateDigitizerEvent(
        kCFAllocatorDefault, ts,
        kIOHIDDigitizerTransducerTypeFinger,
        0, 1, mask,
        0, 0, 0, 0, 0,
        x, y, 0, 0, 0,
        1.0, 1.0, 0
    );
    if (ev) {
        IOHIDEventSetSenderID(ev, SENDER_ID);
        IOHIDEventSetIntegerValue(ev, 0x00700018, mask ? 1 : 0);
        IOHIDEventSetIntegerValue(ev, 0x00700017, mask ? 1 : 0);
    }
    return ev;
}

void ht_tap(int x, int y) {
    ensure_client();
    IOHIDEventRef down = make_touch(x, y, 1);
    IOHIDEventSystemClientDispatchEvent(g_client, down);
    CFRelease(down);
    usleep(16000);
    IOHIDEventRef up = make_touch(x, y, 0);
    IOHIDEventSystemClientDispatchEvent(g_client, up);
    CFRelease(up);
}

void ht_swipe(int x1, int y1, int x2, int y2, float dur) {
    ensure_client();
    int n = (int)(dur * 60.0);
    if (n < 3) n = 3;
    IOHIDEventRef down = make_touch(x1, y1, 1);
    IOHIDEventSystemClientDispatchEvent(g_client, down);
    CFRelease(down);
    usleep(20000);
    for (int i = 1; i < n; i++) {
        float t = (float)i / n;
        int cx = x1 + (x2 - x1) * t;
        int cy = y1 + (y2 - y1) * t;
        IOHIDEventRef mv = make_touch(cx, cy, 2);
        IOHIDEventSystemClientDispatchEvent(g_client, mv);
        CFRelease(mv);
        usleep((dur * 1000000.0) / n);
    }
    IOHIDEventRef up = make_touch(x2, y2, 0);
    IOHIDEventSystemClientDispatchEvent(g_client, up);
    CFRelease(up);
}
