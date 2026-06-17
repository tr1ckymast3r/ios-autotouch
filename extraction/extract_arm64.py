import struct
with open('/tmp/ios_extract/usr/bin/WSDaemon', 'rb') as f:
    data = f.read()
magic, narch = struct.unpack_from('>II', data)
print(f'FAT magic={hex(magic)}, archs={narch}')
for i in range(narch):
    off = 8 + i * 20
    cputype, cpusubtype, offset, size, align = struct.unpack_from('>IIIII', data, off)
    print(f'  arch {i}: cputype={hex(cputype)} offset={offset} size={size}')
    if cputype == 0x0100000c:  # arm64
        print(f'  -> EXTRACTING arm64 at {offset}, {size} bytes')
        with open('/tmp/wsdaemon_arm64', 'wb') as out:
            out.write(data[offset:offset+size])
        print('  -> DONE')
