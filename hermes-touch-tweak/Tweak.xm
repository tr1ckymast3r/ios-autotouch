// Tweak.xm — HermesTouch MobileSubstrate tweak
// Hooks SpringBoard for HID injection + recording
#import <substrate.h>
#import <UIKit/UIKit.h>
#import <IOKit/hid/IOHIDEvent.h>
#import <IOKit/hid/IOHIDEventSystem.h>
#import <IOKit/hid/IOHIDEventTypes.h>

#define SENDER_ID 0x8000000812345678ULL

// ─── Forward declarations ───
@interface SpringBoard : UIApplication
- (void)_handleHIDEvent:(IOHIDEventRef)event;
@end

@interface SBMainWorkspace : NSObject
- (void)_handleHIDEvent:(IOHIDEventRef)event;
@end

// ─── HID Injection Engine ───
static IOHIDEventSystemClientRef g_hidClient = NULL;

static void HTEnsureClient(void) {
    if (!g_hidClient) {
        g_hidClient = IOHIDEventSystemClientCreate(kCFAllocatorDefault);
        NSLog(@"[HermesTouch] HID client = %p", g_hidClient);
    }
}

static IOHIDEventRef HTCreateDigitizerEvent(int x, int y, uint32_t mask) {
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
        if (mask) {
            IOHIDEventSetIntegerValue(ev, 0x00700018 /* Range */, 1);
            IOHIDEventSetIntegerValue(ev, 0x00700017 /* Touch */, 1);
        } else {
            IOHIDEventSetIntegerValue(ev, 0x00700018, 0);
            IOHIDEventSetIntegerValue(ev, 0x00700017, 0);
        }
    }
    return ev;
}

// Public injection API (called from HTTP server)
void HTInjectTap(int x, int y) {
    HTEnsureClient();
    IOHIDEventRef down = HTCreateDigitizerEvent(x, y, 0x01);
    IOHIDEventSystemClientDispatchEvent(g_hidClient, down);
    CFRelease(down);
    usleep(16000);
    IOHIDEventRef up = HTCreateDigitizerEvent(x, y, 0x00);
    IOHIDEventSystemClientDispatchEvent(g_hidClient, up);
    CFRelease(up);
}

void HTInjectSwipe(int x1, int y1, int x2, int y2, float duration) {
    HTEnsureClient();
    int steps = MAX(3, (int)(duration * 60.0));
    IOHIDEventRef down = HTCreateDigitizerEvent(x1, y1, 0x01);
    IOHIDEventSystemClientDispatchEvent(g_hidClient, down);
    CFRelease(down);
    usleep(20000);
    for (int i = 1; i < steps; i++) {
        float t = (float)i / steps;
        int cx = x1 + (x2 - x1) * t;
        int cy = y1 + (y2 - y1) * t;
        IOHIDEventRef mv = HTCreateDigitizerEvent(cx, cy, 0x02);
        IOHIDEventSystemClientDispatchEvent(g_hidClient, mv);
        CFRelease(mv);
        usleep(duration * 1000000.0 / steps);
    }
    IOHIDEventRef up = HTCreateDigitizerEvent(x2, y2, 0x00);
    IOHIDEventSystemClientDispatchEvent(g_hidClient, up);
    CFRelease(up);
}

void HTInjectKeyDown(uint16_t usagePage, uint16_t usage) {
    HTEnsureClient();
    uint64_t ts = mach_absolute_time();
    IOHIDEventRef ev = IOHIDEventCreateKeyboardEvent(kCFAllocatorDefault, ts,
        usagePage, usage, YES, 0);
    IOHIDEventSetSenderID(ev, SENDER_ID);
    IOHIDEventSystemClientDispatchEvent(g_hidClient, ev);
    CFRelease(ev);
}

void HTInjectKeyUp(uint16_t usagePage, uint16_t usage) {
    HTEnsureClient();
    uint64_t ts = mach_absolute_time();
    IOHIDEventRef ev = IOHIDEventCreateKeyboardEvent(kCFAllocatorDefault, ts,
        usagePage, usage, NO, 0);
    IOHIDEventSetSenderID(ev, SENDER_ID);
    IOHIDEventSystemClientDispatchEvent(g_hidClient, ev);
    CFRelease(ev);
}

// ─── SpringBoard Hooks ───
static void (*orig_SB_handleHIDEvent)(SpringBoard *, SEL, IOHIDEventRef);
static void hook_SB_handleHIDEvent(SpringBoard *self, SEL _cmd, IOHIDEventRef event) {
    // Record touch events for potential script recording
    orig_SB_handleHIDEvent(self, _cmd, event);
}

static void (*orig_SMW_handleHIDEvent)(SBMainWorkspace *, SEL, IOHIDEventRef);
static void hook_SMW_handleHIDEvent(SBMainWorkspace *self, SEL _cmd, IOHIDEventRef event) {
    orig_SMW_handleHIDEvent(self, _cmd, event);
}

// ─── Constructor ───
__attribute__((constructor))
static void hermes_touch_init(void) {
    NSLog(@"[HermesTouch] Loaded — HID injection ready");
    
    MSHookMessageEx(
        objc_getClass("SpringBoard"),
        @selector(_handleHIDEvent:),
        (IMP)&hook_SB_handleHIDEvent,
        (IMP *)&orig_SB_handleHIDEvent
    );
    
    MSHookMessageEx(
        objc_getClass("SBMainWorkspace"),
        @selector(_handleHIDEvent:),
        (IMP)&hook_SMW_handleHIDEvent,
        (IMP *)&orig_SMW_handleHIDEvent
    );
}
