#pragma once
#ifdef __cplusplus
extern "C" {
#endif

typedef enum { MPFlipsApply, MPFlipsCreateIPS, MPFlipsCreateDelta, MPFlipsCreateLinear } MPFlipsOperation;
typedef enum { MPFlipsSuccess, MPFlipsWarning, MPFlipsFailure } MPFlipsStatus;
typedef struct { MPFlipsStatus status; const char *description; } MPFlipsResult;
MPFlipsResult MPFlipsRun(MPFlipsOperation operation, const char *first, const char *second, const char *output);

#ifdef __cplusplus
}
#endif
