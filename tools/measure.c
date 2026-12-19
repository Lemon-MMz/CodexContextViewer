// clang -O2 tools/measure.c -o build/measure && build/measure PID SECONDS
#include <libproc.h>
#include <mach/mach_time.h>
#include <stdio.h>
#include <stdlib.h>
#include <time.h>
#include <unistd.h>
static double now(void) { return clock_gettime_nsec_np(CLOCK_MONOTONIC) / 1e9; }
int main(int argc, char **argv) {
  if (argc != 3)
    return 2;
  int pid = atoi(argv[1]), seconds = atoi(argv[2]);
  if (pid <= 0 || seconds < 1)
    return 2;
  mach_timebase_info_data_t tb;
  mach_timebase_info(&tb);
  struct rusage_info_v6 a, b;
  double start = now(), foot = 0;
  if (proc_pid_rusage(pid, RUSAGE_INFO_V6, (rusage_info_t *)&a))
    return 3;
  for (int i = 0; i < seconds; i++) {
    sleep(1);
    if (proc_pid_rusage(pid, RUSAGE_INFO_V6, (rusage_info_t *)&b))
      return 3;
    foot += b.ri_phys_footprint / 1048576.;
  }
  double t = now() - start;
  printf(
      "%.2fs single_core_CPU=%.3f%% average_footprint=%.2fMiB "
      "process_estimate=%.3fmW interrupt_wakeups=%.2f/s\n",
      t,
      (b.ri_system_time - a.ri_system_time + b.ri_user_time - a.ri_user_time) *
          (double)tb.numer / tb.denom / 1e7 / t,
      foot / seconds, (b.ri_energy_nj - a.ri_energy_nj) / 1e6 / t,
      (b.ri_interrupt_wkups - a.ri_interrupt_wkups) / t);
}
