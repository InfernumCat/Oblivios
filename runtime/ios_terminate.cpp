#if defined(LB_IOS)

#include "rt.h"

#include <exception>
#include <execinfo.h>
#include <unistd.h>
#include <typeinfo>

/* These runtime entry points are implemented in C translation units. */
extern "C" CPU *rt_current_cpu(void);
extern "C" void rt_dump_ic_trace(void);

namespace {

static void lb_ios_terminate_handler() noexcept {
    static const char header[] = "\n=== C++ TERMINATE DIAGNOSTICS (before abort) ===\n";
    (void)!write(STDERR_FILENO, header, sizeof(header) - 1);

    fprintf(stderr, "TERMINATE: host_tid=%u\n", rt_host_tid());

    /* std::terminate may be entered because a joinable std::thread was
     * destroyed, an exception escaped a thread entry point, or an exception
     * was thrown during stack unwinding. Report the active exception if any. */
    std::exception_ptr ep = std::current_exception();
    if (ep) {
        try {
            std::rethrow_exception(ep);
        } catch (const std::exception& e) {
            fprintf(stderr, "TERMINATE: active_exception=%s what=%s\n",
                    typeid(e).name(), e.what());
        } catch (...) {
            fprintf(stderr, "TERMINATE: active_exception=non-std-or-unknown\n");
        }
    } else {
        fprintf(stderr, "TERMINATE: no active exception (possible explicit terminate / joinable thread destructor)\n");
    }

    CPU *guest = rt_current_cpu();
    if (guest) {
        fprintf(stderr,
            "TERMINATE GUEST CPU=%p thread=%p fs_base=%08x "
            "eax=%08x ecx=%08x edx=%08x ebx=%08x "
            "esp=%08x ebp=%08x esi=%08x edi=%08x ret=%08x\n",
            (void *)guest, guest->thread, guest->fs_base,
            guest->r[0], guest->r[1], guest->r[2], guest->r[3],
            guest->r[4], guest->r[5], guest->r[6], guest->r[7],
            MEM ? M32(guest->r[4]) : 0);
    } else {
        fprintf(stderr, "TERMINATE GUEST CPU unavailable on this host thread\n");
    }

    /* Ordinary terminate context, not a POSIX signal handler. */
    rt_dump_ic_trace();

    void *frames[96];
    int count = backtrace(frames, 96);
    fprintf(stderr, "TERMINATE HOST BACKTRACE (origin, before abort):\n");
    backtrace_symbols_fd(frames, count, STDERR_FILENO);
    fflush(stderr);

    /* Preserve normal std::terminate semantics after diagnostics. */
    abort();
}

} // namespace

extern "C" void rt_install_terminate_handler(void) {
    std::set_terminate(lb_ios_terminate_handler);
}

#endif
