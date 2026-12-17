// macOS sampling adapter. This header is only used by the native executable.
#ifndef YB_DARWIN_MEMORY_H
#define YB_DARWIN_MEMORY_H
#include "Memory.h"
#include <mach/mach.h>
#include <sys/sysctl.h>
#include <sys/resource.h>
#include <libproc.h>
#include <unistd.h>

static Memory readMemory(void) {
    static mach_port_t host;
    static vm_size_t bytesPerPage;
    static uint64_t ram;
    if (!host)
        host = mach_host_self();
    if (!bytesPerPage && host_page_size(host, &bytesPerPage) != KERN_SUCCESS)
        return (Memory){0};
    size_t size = sizeof(ram);
    if (!ram && sysctlbyname("hw.memsize", &ram, &size, NULL, 0) != 0)
        return (Memory){0};
    vm_statistics64_data_t v = {0};
    mach_msg_type_number_t n = HOST_VM_INFO64_COUNT;
    if (host_statistics64(host, HOST_VM_INFO64, (host_info64_t)&v, &n) != KERN_SUCCESS)
        return (Memory){0};
    int level = 0;
    size = sizeof(level);
    if (sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, NULL, 0) != 0)
        level = 0;
    struct xsw_usage swap = {0};
    size = sizeof(swap);
    bool valid = sysctlbyname("vm.swapusage", &swap, &size, NULL, 0) == 0;
    return usage(ram, bytesPerPage, v.internal_page_count, v.purgeable_count, v.wire_count,
                 v.compressor_page_count, level, valid, swap.xsu_used);
}

static bool footprint(int pid, Bytes *out) {
    struct rusage_info_v2 info = {0};
    if (proc_pid_rusage(pid, RUSAGE_INFO_V2, (rusage_info_t *)&info) != 0)
        return false;
    *out = info.ri_phys_footprint;
    return true;
}

// Exercise the real system APIs on the host without launching windows or touching other apps.
static int memorySelfTest(void) {
    Memory sample = readMemory();
    if (!sample.total || !sample.used || sample.used > sample.total ||
        sample.used != sample.app + sample.wired + sample.compressed) {
        fprintf(stderr, "System memory sampling failed.\n");
        return 1;
    }
    Bytes own = 0;
    if (!footprint(getpid(), &own) || !own) {
        fprintf(stderr, "Process footprint unavailable.\n");
        return 1;
    }
    printf("OK | system memory and process footprint | pressure %s | swap %s\n",
           sample.level ? "available" : "unknown", sample.swapValid ? "available" : "unknown");
    return 0;
}
#endif
