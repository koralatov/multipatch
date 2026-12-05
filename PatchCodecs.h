#pragma once
#include "adapters/FlipsBridge.h"
#include "ppfdev/ppf3.h"
#include "librup/librup.h"
#include "MPXDeltaStream.h"

int bsdiff_perform(const char *original, const char *modified, const char *patch);
int bspatch_perform(const char *original, const char *output, const char *patch);
