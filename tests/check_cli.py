"""Check the installed command with files selected as a user would select them."""
from pathlib import Path
import random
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
