#pragma once
#include <stdbool.h>
#include <stdio.h>

int MPXDeltaStream(bool encode, FILE *input, FILE *base, FILE *output, bool ignoreChecksum);
