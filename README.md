# Hermes Touch — iOS Autotouch Reverse Engineering & Reimplementation

Reverse engineering of **iOSAutomate** (autotouch tweak for jailbroken iOS) and reimplementation as a standalone HID injection library for iOS automation.

## Project Structure

```
ios-autotouch/
├── README.md                    ← This file
├── hermescore/                  ← Standalone HID injection dylib (NO MobileSubstrate needed)
│   └── hermescore.c             → Single-file C dylib: ht_tap(x,y), ht_swipe(x1,y1,x2,y2,dur)
├── hermed/                      ← HID daemon with HTTP REST API
│   ├── hermed.c                 → Daemon: HTTP server + touch injection (runs as root)
│   └── hermed_ent.xml           → Required entitlements for HID dispatch
├── hermes-touch-tweak/          ← MobileSubstrate tweak (full alternative, requires Theos)
│   ├── Makefile                 → Theos build config
│   ├── Tweak.xm                 → SpringBoard hooks + HID injection
│   ├── HIDInjector.h/m          → Pure C touch functions
│   ├── HTTPServer.m             → Embedded HTTP server
│   └── control                  → .deb package metadata
├── extraction/                  ← Tools to extract arm64 binaries from iOSAutomate .deb
│   ├── extract_arm64.py
│   └── extract_arm64_v2.py
└── analysis/                    ← Reverse engineering notes
```

## How iOS Automate Works (Reverse Engineering Summary)

### Architecture

```
Client (Lua/Python/HTTP)
    ↓
WSDaemon (root LaunchDaemon, Unix socket /var/tmp/wsd.sock)
    ↓
MobileSubstrate dylib (injected into SpringBoard)
    ↓
IOKit IOHIDEventSystemClientDispatchEvent()
    ↓
iPhone touch screen
```

### Key Components

| Component | File | Role |
|-----------|------|------|
| WSDaemon | `/usr/bin/WSDaemon` (FAT arm64+arm64e) | WebSocket server, root daemon |
| Dylib tweak | `i7ad1e9f13fa7fb46306mf58faaa4270d.dylib` | HID injection + Lua 5.3/5.4 engine |
| Lua module | `WSLuaModule.dylib` | Exposes 60+ Lua functions |

### SpringBoard Hooks (from dylib)

| Class Hooked | Method | Purpose |
|-------------|--------|---------|
| `SpringBoard` | `_handleHIDEvent:` | Intercept all HID events |
| `SBMainWorkspace` | `_handleHIDEvent:` | Workspace-level HID intercept |
| `UIResponder` | `becomeFirstResponder`/`resignFirstResponder` | Track keyboard focus |
| `SBApplicationController` | `applicationActivated:` | Track foreground app |
| `SBAlertItemsController` | `activateAlertItem:` | Detect alerts/popups |
| `SB$AXSettings` | `zoomScale`/`zoomTouchLevel` | Disable accessibility zoom interference |

### HID Injection Pipeline

```c
// Step 1: Create HID event system client
IOHIDEventSystemClientRef client = IOHIDEventSystemClientCreate(kCFAllocatorDefault);

// Step 2: Create digitizer event (touch down)
uint64_t ts = mach_absolute_time();
IOHIDEventRef event = IOHIDEventCreateDigitizerEvent(
    kCFAllocatorDefault, ts,
    kIOHIDDigitizerTransducerTypeFinger,  // transducer type
    0, 1,                                  // index, identifier
    0x01,                                  // event mask (touch)
    0, 0, 0, 0, 0,                        // reserved
    x, y,                                  // coordinates
    0, 0, 0,                              // reserved
    1.0, 1.0, 0                           // quality, density, irregularity
);

// Step 3: Set sender ID (fixed: 0x8000000812345678)
IOHIDEventSetSenderID(event, 0x8000000812345678ULL);

// Step 4: Set digitizer properties
IOHIDEventSetIntegerValue(event, 0x00700018, 1);  // kIOHIDEventFieldDigitizerRange
IOHIDEventSetIntegerValue(event, 0x00700017, 1);  // kIOHIDEventFieldDigitizerTouch

// Step 5: ⭐ DISPATCH (the key function!)
IOHIDEventSystemClientDispatchEvent(client, event);
CFRelease(event);

// Step 6: Wait, then send touch-up event with mask=0
```

### Critical Discovery: `IOHIDEventSystemClientDispatchEvent`

This is the **PRIVATE** IOKit function that actually posts events.

- ❌ `IOHIDEventPostEvent()` — Does NOT exist on iOS (macOS only)
- ✅ `IOHIDEventSystemClientDispatchEvent()` — The correct function on iOS

Without proper entitlements `com.apple.hid.manager.user-access-protected`, events are silently dropped.

### Lua API (60+ functions exposed by iOSAutomate)

| Group | Functions |
|-------|-----------|
| **Touch** | `tap(x,y)`, `swipe(x1,y1,x2,y2,ms)`, `touchDown(id,x,y)`, `touchMove(id,x,y)`, `touchUp(id,x,y)` |
| **Keyboard** | `keyDown(hid)`, `keyUp(hid)`, `typeKeys("text")`, `typeText("text")` |
| **App** | `appRun(bundleId)`, `appKill(bundleId)`, `appState(bundleId)`, `pressHome()` |
| **Screen** | `screenshot()`, `screenSize()`, `screenWidth()`, `screenHeight()` |
| **Vision** | `findImage(path, count, sim, region)`, `findColor(hex, count, region)`, `ocr(region)`, `findText(text, region)` |

### LaunchDaemon Config (WSDaemon)

```xml
UserName: root
Nice: -20 (max priority)
JetsamPriority: 21, MemoryLimit: 200MB
KeepAlive: true (auto-restart on crash)
ProcessType: Interactive
DISABLE_TWEAKS=1
```

## Building

### hermescore.dylib (standalone, NO dependencies)

```bash
# Requires: clang + lld + iPhoneOS SDK (15.x)
SDK=/path/to/iPhoneOS15.6.sdk

clang \
  -target arm64-apple-ios15.0 \
  -isysroot "$SDK" \
  -fuse-ld=lld \
  -dynamiclib \
  -o hermescore.dylib \
  hermescore.c \
  -framework CoreFoundation

# Sign with entitlements
ldid -Sentitlements.xml hermescore.dylib
```

### hermed (daemon with HTTP server)

```bash
clang \
  -target arm64-apple-ios15.0 \
  -isysroot "$SDK" \
  -fuse-ld=lld \
  -o hermed \
  hermed.c \
  -framework CoreFoundation

# Sign with HID entitlements
ldid -Shermed_ent.xml hermed
```

### hermes-touch-tweak (MobileSubstrate + Theos)

```bash
# Requires: Theos build system
make package
```

## Usage

### Python ctypes

```python
import ctypes
dylib = ctypes.CDLL("/var/mobile/hermescore.dylib")
dylib.ht_init()
dylib.ht_tap(200, 300)
dylib.ht_swipe(100, 500, 100, 100, 0.5)
```

### HTTP REST API (hermed daemon)

```bash
# Health check
curl http://iphone:8887/health

# Tap at coordinates
curl -X POST http://iphone:8887/touch \
  -H 'Content-Type: application/json' \
  -d '{"x":200,"y":300}'

# Swipe
curl -X POST http://iphone:8887/swipe \
  -H 'Content-Type: application/json' \
  -d '{"x1":100,"y1":500,"x2":100,"y2":100,"duration":0.5}'
```

## Deployment Requirements

1. **Jailbroken iPhone** (palera1n, checkra1n, etc.)
2. **Root access** — hermed must run as root via LaunchDaemon, or dylib must be loaded into SpringBoard
3. **MobileSubstrate/ElleKit** (for tweak approach only)
4. **Entitlements** — binary must be signed with `com.apple.hid.manager.user-access-protected`

## Why Python ctypes IOKit Fails

The Python-based approach (v1/v2/v3) creates valid HID events but they're **silently dropped** by `backboardd` because the Python process (mobile user) doesn't have the proper HID dispatch permissions. The injection **must happen inside SpringBoard's process space** or a process with the right entitlements.

## Credits

- Reverse engineering target: iOSAutomate by nvfrk (kiiimrepo.com)
- Tooling: ldid (Procursus), clang/lld (LLVM), Theos
