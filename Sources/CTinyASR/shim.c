#include "tinyasr_gcd.h"
#include <dispatch/dispatch.h>
#include <sys/sysctl.h>

static void gcd_parallel_for_asr(void *user, size_t n, tinyasr_task task, void *ctx) {
    (void)user;
    dispatch_apply_f(n, DISPATCH_APPLY_AUTO, ctx, task);
}

static void gcd_parallel_for_lid(void *user, size_t n, tinylid_task task, void *ctx) {
    (void)user;
    dispatch_apply_f(n, DISPATCH_APPLY_AUTO, ctx, task);
}

uint32_t voicer_perf_core_count(void) {
    int count = 0;
    size_t size = sizeof(count);
    if (sysctlbyname("hw.perflevel0.physicalcpu", &count, &size, NULL, 0) == 0 && count > 0) {
        return (uint32_t)count;
    }
    if (sysctlbyname("hw.physicalcpu", &count, &size, NULL, 0) == 0 && count > 0) {
        return (uint32_t)count;
    }
    return 2;
}

void voicer_tinyasr_use_gcd(tinyasr_models *m, uint32_t threads) {
    if (!m) return;
    uint32_t t = threads > 0 ? threads : voicer_perf_core_count();
    if (t > 4) t = 4; // TinyASR docs note 4 perf cores is optimal on Apple Silicon
    tinyasr_set_parallel_for(m, gcd_parallel_for_asr, NULL, t);
}

void voicer_tinylid_use_gcd(TinylidModel *m, uint32_t threads) {
    if (!m) return;
    uint32_t t = threads > 0 ? threads : voicer_perf_core_count();
    if (t > 4) t = 4;
    tinylid_set_parallel_for(m, gcd_parallel_for_lid, NULL, t);
}
