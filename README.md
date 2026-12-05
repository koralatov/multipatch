# MultiPatch
MultiPatch is an all-in-one file patching utility for macOS. 

## Applying and creating patches

The Mac app requires macOS 13 or later.  Choose a patch and its original file, then choose where to save the result.  MultiPatch recognises the patch by its contents, including when its extension is missing.  Both inputs must be regular files.  Ninja support covers single-file Ninja 2 patches.

| Format | Apply | Create | Output extension |
| --- | --- | --- | --- |
| BPS | Yes | Delta or Linear | `.bps` |
| IPS | Yes | Yes | `.ips` |
| PPF | Yes | PPF3, equal-sized files | `.ppf` |
| XDelta | Yes | Yes | `.delta`, `.xdelta`, or `.dat` |
| BSDiff | Yes | Yes | `.bdf` or `.bsdiff` |
| UPS | Yes | No | |
| Ninja 2 | Yes | No | |

The command requires macOS 11 or later.  It selects the encoder from the output extension and uses Delta for BPS creation.

```sh
cmdMultiPatch --create original.bin modified.bin changes.bps
cmdMultiPatch --apply changes.bps original.bin patched.bin
```

## Building

Clone with `git clone --recurse-submodules`, or run `git submodule update --init` in an existing checkout.  Install Xcode and the XZ headers (`brew install xz`), then open `MultiPatch.xcodeproj`.  The `MultiPatcher` target builds the app and its embedded patch worker.  The `cmdMultiPatch` target builds the command.

## License
MultiPatch is built using open source code taken from various sources. The code for each patching algorithm used falls under different licenses, and any changes made will need to adhere to the specific license for that code. The MultiPatch application itself is released under the GPL in an effort to be compatible with the licenses of the patching libraries contained within. The licenses employed by each patching library used are listed below:

**UPS, BPS and IPS use Floating IPS (FLIPS) by Alcaro.**  
\- Released under the GPLv3.  
**PPF uses ApplyPPF and MakePPF by Icarus.**  
\- Released under a "feel free to use this source" clause.
**XDelta uses XDelta3 by Josh MacDonald and others.**  
\- Released under the GPL.  
**BSDiff uses BSDiff by Colin Percival**  
\- Released under custom license. See source code for details.  
**Ninja2 uses LibRUP by Paul Kratt, translated from code by Derrick Sobodash**  
\- Released under the GPLv2.
