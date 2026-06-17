import struct
with open('/tmp/ios_extract/usr/bin/WSDaemon', 'rb') as f:
    data = f.read()
magic, narch = struct.unpack_from('>II', data)
print(f'FAT magic={hex(magic)}, archs={narch}')
for i in range(narch):
    off = 8 + i * 20
    cputype, cpusubtype, offset, size, align = struct.unpack_from('>IIIII', data, off)
    arch_name = f'arm64e (caps=0x{cpusubtype:x})' if cpusubtype else 'arm64'
    print(f'  arch {i}: {arch_name} offset={offset} size={size}')
    if cpusubtype == 0:  # pure arm64, not arm64e
        print(f'  -> EXTRACTING arm64 slice')
        with open('/tmp/wsdaemon_arm64', 'wb') as out:
            out.write(data[offset:offset+size])
        # Also copy dylib (already arm64)
        import shutil
        src = '/tmp/ios_extract/Library/MobileSubstrate/DynamicLibraries/'
        for fname in ['    i7ad1e9f13fa7fb46306mf58faaa4270d.dylib',
                       '    i7ad1e9f13fa7fb46306mf58faaa4270d.plist',
                       '    iambtn.plist']:
            full = src + fname
            if not 'roothidepatch' in fname:
                dst = '/tmp/' + fname.strip().replace(' ', '_')
                shutil.copy(full, dst)
                print(f'  -> Copied {fname.strip()} -> {dst}')
        print('  -> DONE')
