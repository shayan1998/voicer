#ifndef TINYASR_GCD_H
#define TINYASR_GCD_H

#include "tinyasr.h"
#include "tinylid.h"

#ifdef __cplusplus
extern "C" {
#endif

void voicer_tinyasr_use_gcd(tinyasr_models *m, uint32_t threads);
void voicer_tinylid_use_gcd(TinylidModel *m, uint32_t threads);
uint32_t voicer_perf_core_count(void);

#ifdef __cplusplus
}
#endif

#endif
