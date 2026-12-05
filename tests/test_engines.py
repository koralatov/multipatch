"""Portable byte-for-byte regression checks. Build the libraries outside the source tree."""
import ctypes
import hashlib
import os
from pathlib import Path
import random
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


class EngineTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.build = tempfile.TemporaryDirectory()
        for name, sources in [('ppf', ['ppfdev/applyppf3_linux.c', 'ppfdev/makeppf3_linux.c']),
                              ('rup', ['librup/librup.c', 'librup/md5.c']),
                              ('bsd', ['bsdiff/bsdiff.c', 'bsdiff/bspatch.c'])]:
            library = Path(cls.build.name) / (name + '.so')
            subprocess.run(['cc', '-shared', '-fPIC', '-O2', *sources, '-o', library,
                            *([os.getenv('BZ2_LINK', '-lbz2')] if name == 'bsd' else [])],
                           cwd=ROOT, check=True)
            setattr(cls, name, ctypes.CDLL(str(library)))

    @classmethod
    def tearDownClass(cls):
        cls.build.cleanup()

    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.base, self.mod, self.out, self.patch = [
            Path(self.temp.name) / name for name in ('original', 'modified', 'output', 'patch')]

    def call(self, fn, *paths):
        return fn(*(os.fsencode(p) for p in paths))

    def test_ppf_round_trip(self):
        for size in (32, 131072, 1048901):
            original = random.Random(12).randbytes(size)
            for changed in (original, original[:9] + bytes(400)[:size-9] + original[409:]):
                self.base.write_bytes(original)
                self.mod.write_bytes(changed)
                self.assertEqual(self.call(self.ppf.makePPF, self.base, self.mod, self.patch), 0)
                self.assertEqual(self.call(self.ppf.applyPPF, self.base, self.patch), 0)
                self.assertEqual(self.base.read_bytes(), changed)

    def test_ppf_rejects_size_change(self):
        self.base.write_bytes(b'old')
        self.mod.write_bytes(b'longer')
        self.assertNotEqual(self.call(self.ppf.makePPF, self.base, self.mod, self.patch), 0)
        self.assertFalse(self.patch.exists())

    def test_bsdiff_grow_and_shrink(self):
        for old, new in [(b'abcd'*50000, b'bcd'*98000), (b'abcdef'*20000, b'tiny')]:
            self.base.write_bytes(old)
            self.mod.write_bytes(new)
            self.assertEqual(self.call(self.bsd.bsdiff_perform, self.base, self.mod, self.patch), 0)
            self.assertEqual(self.call(self.bsd.bspatch_perform, self.base, self.out, self.patch), 0)
            self.assertEqual(self.out.read_bytes(), new)

    def test_rup_forward_and_reverse(self):
        old, new = b'abcdef', b'abcxefgh'
        header = b'NES\x1a'+bytes(12)
        record = bytes([1,0,1,1,len(old),1,len(new)])
        delta = bytes([2,1,3,1,1,ord('d') ^ ord('x')])
        tail = b'A'+bytes([1,2])+bytes(x ^ 255 for x in new[-2:])
        self.patch.write_bytes(b'NINJA2'.ljust(2048,b'\0') + record + hashlib.md5(old).digest()
                               + hashlib.md5(new).digest() + tail + delta + b'\0')
        self.base.write_bytes(header+old)
        for expected in [new,old]:
            self.assertEqual(self.call(self.rup.rup2_apply, self.patch, self.base), 0)
            self.assertEqual(self.base.read_bytes(), header+expected)


if __name__ == '__main__':
    unittest.main()
