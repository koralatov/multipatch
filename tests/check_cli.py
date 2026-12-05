"""Check the installed command with files selected as a user would select them."""
from pathlib import Path
import hashlib
import random
import zlib
import subprocess
import sys
import tempfile

command = Path(sys.argv[1]).resolve()
with tempfile.TemporaryDirectory() as working:
    root = Path(working)
    original, modified, result = [root / n for n in ('Original file', 'Modified file', 'Result')]
    data = random.Random(42).randbytes(128 * 1024)
    changed = data[:100] + b'edit' + data[104:]
    original.write_bytes(data)
    modified.write_bytes(changed)
    for suffix in ('ips', 'bps', 'ppf', 'bsdiff', 'delta'):
        patch = root / ('file.' + suffix)
        subprocess.run([command, '--create', original, modified, patch], check=True)
        anonymous = patch.replace(root / 'extensionless')
        subprocess.run([command, '--apply', anonymous, original, result], check=True)
        assert result.read_bytes() == changed, suffix
        if suffix == 'bps':
            result.write_bytes(b'keep me')
            assert subprocess.run([command, '--apply', anonymous, modified, result]).returncode != 0
            assert result.read_bytes() == b'keep me'
    assert subprocess.run([command, '--apply', anonymous, original, original]).returncode != 0
    assert original.read_bytes() == data

    # Keep distant source matches available across the whole image.
    data = bytearray(random.Random(73).randbytes(8 * 1024 * 1024))
    original.write_bytes(data)
    for offset in range(0, len(data), 65536):
        data[offset] ^= 31
    modified.write_bytes(data)
    patch = root / 'sparse.delta'
    subprocess.run([command, '--create', original, modified, patch], check=True)
    assert patch.stat().st_size < 4096, patch.stat().st_size
    subprocess.run([command, '--apply', patch, original, result], check=True)
    assert result.read_bytes() == data

    # The in-place codecs must edit a private copy even when the input is a link.
    old, new = b'abcdef', b'abcxef'
    original.write_bytes(old)
    modified.write_bytes(new)
    source_link = root / 'linked original'
    source_link.symlink_to(original)
    patch = root / 'linked.ppf'
    subprocess.run([command, '--create', original, modified, patch], check=True)

    # A single XOR run at offset three, followed by input, output, and patch CRCs.
    ups = b'UPS1' + bytes([0x86, 0x86, 0x83, old[3] ^ new[3], 0])
    for payload in (old, new):
        ups += zlib.crc32(payload).to_bytes(4, 'little')
    ups += zlib.crc32(ups).to_bytes(4, 'little')
    rup = (b'NINJA2'.ljust(2048, bytes(1)) + bytes([1, 0, 0, 1, 6, 1, 6])
           + hashlib.md5(old).digest() + hashlib.md5(new).digest()
           + bytes([2, 1, 3, 1, 1, old[3] ^ new[3], 0]))
    for payload in (patch.read_bytes(), ups, rup):
        patch.write_bytes(payload)
        linked_patch = root / 'linked patch'
        linked_patch.symlink_to(patch)
        subprocess.run([command, '--apply', linked_patch, source_link, result], check=True)
        assert not result.is_symlink() and result.read_bytes() == new
        assert original.read_bytes() == old
        linked_patch.unlink()
