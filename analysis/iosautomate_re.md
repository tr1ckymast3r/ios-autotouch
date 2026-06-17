# iOSAutomate Reverse Engineering Notes

## Binary Extraction

iOSAutomate ships as a FAT binary containing both arm64 and arm64e slices.

### WSDaemon Structure
```
FAT magic: 0xcafebabe, 2 architectures
  arch 0: arm64          offset=16384   size=93536
  arch 1: arm64e (0x2)   offset=114688  size=93248
```

### Files extracted from .deb
```
usr/bin/WSDaemon                          → Main daemon (FAT)
Library/MobileSubstrate/DynamicLibraries/
  i7ad1e9f13fa7fb46306mf58faaa4270d.dylib → Touch tweak (arm64, 2.8MB)
  i7ad1e9f13fa7fb46306mf58faaa4270d.plist → Tweak filter plist
  iambtn.plist                             → Button tweak filter
Library/LaunchDaemons/
  com.nvfrk.wsdaemon.plist                → LaunchDaemon config
```

### plist Filters (which apps get the tweak)
```xml
<key>Filter</key>
<dict>
    <key>Bundles</key>
    <array>
        <string>com.apple.springboard</string>
        <string>com.apple.Preferences</string>
        <string>com.facebook.Facebook</string>
    </array>
</dict>
```

## Dylib Linked Frameworks
```
@rpath/WSLuaModule.dylib
libobjc.A.dylib
Foundation, CoreFoundation, UIKit, CoreGraphics
QuartzCore, Security, Photos, AVFoundation
ImageIO, MobileCoreServices, IOKit
libc++.1.dylib, libSystem.B.dylib
libsubstrate.dylib (@loader_path/.jbroot/usr/lib/)
AVFAudio, Accelerate, CFNetwork, CoreServices
IOSurface, Vision, libz.1.dylib
```

## Dylib ObjC Classes

| Class | Role |
|-------|------|
| `ws_151495da003e49ac` | Script instance (key, queue, forceStoppedByUser) |
| `ws_68bf136d1256e4e9` | Script engine (Lua state, run/stop/pause scripts) |
| `ws_5977ac7b5dd92622` | WebSocket server (startOnPort, jsonResponse) |
| `_WSAlbumHelper` | Photo album management for screenshots |

## WSDaemon Operations
```
ping, set_time, set_brightness, set_dns, set_proxy
clear_proxy, tcc_reset, lc_save, lc_verify
install_deb, shell, internal, install_pkg
```

## Key String Constants
```
SenderID:          0x8000000812345678
HID entitlement:   com.apple.hid.manager.user-access-protected
Field Range:       0x00700018
Field Touch:       0x00700017
```

## LaunchDaemon Anti-Interference
The LaunchDaemon executes this on startup to kill competing daemons:
```bash
sleep 10 && launchctl unload /System/Library/LaunchDaemons/com.apple.duetexpertd.plist
killall -9 duetexpertd  # repeated 5 times with 5s intervals
```

## iOS Version Artifacts
- Build path reveals dev environment: `/home/adminn/Downloads/Webstream_NEW_BACKUP_v118_LocalStorageNamespace_20260328_1640/HTTP8888/WSDaemonSub/`
- Uses Theos build system (`.theos/obj/debug/arm64e/`)
- RootHide/rootless compatible (checks for `/var/jb/` prefix)
