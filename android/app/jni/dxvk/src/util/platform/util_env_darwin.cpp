#include "util_env.h"

#include <filesystem>
#include <mach-o/dyld.h>
#include <pthread.h>
#include <string>
#include <vector>

namespace dxvk::env {

  std::string getExePath() {
    uint32_t size = 0;
    _NSGetExecutablePath(nullptr, &size);

    if (!size)
      return {};

    std::vector<char> path(size);
    if (_NSGetExecutablePath(path.data(), &size) != 0)
      return {};

    return std::string(path.data());
  }


  void setThreadName(const std::string& name) {
    // Darwin names the current thread with the one-argument pthread API.
    pthread_setname_np(name.substr(0, 63).c_str());
  }


  bool createDirectory(const std::string& path) {
    return std::filesystem::create_directories(path);
  }

}
