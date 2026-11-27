#pragma once

#ifdef __cplusplus
extern "C" {
#endif

/* Executes a tiny offscreen Metal render pass and returns 1 on success. */
int ios_metal_probe_run(void);

#ifdef __cplusplus
}
#endif
