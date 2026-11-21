#include "util_string.h"

#include <algorithm>
#include <cstdint>
#include <string>

namespace dxvk::str {
namespace {

  void appendWide(std::wstring& output, uint32_t codePoint) {
    if constexpr (sizeof(wchar_t) == 2) {
      if (codePoint <= 0xffff) {
        output.push_back(static_cast<wchar_t>(codePoint));
      } else {
        codePoint -= 0x10000;
        output.push_back(static_cast<wchar_t>(0xd800 + (codePoint >> 10)));
        output.push_back(static_cast<wchar_t>(0xdc00 + (codePoint & 0x3ff)));
      }
    } else {
      output.push_back(static_cast<wchar_t>(codePoint));
    }
  }

  std::wstring decodeUtf8(const char* input) {
    std::wstring output;
    if (!input)
      return output;

    const auto* bytes = reinterpret_cast<const unsigned char*>(input);
    size_t i = 0;
    while (bytes[i]) {
      uint32_t cp = 0xfffd;
      size_t count = 1;
      const unsigned char a = bytes[i];

      if (a <= 0x7f) {
        cp = a;
      } else if (a >= 0xc2 && a <= 0xdf && (bytes[i + 1] & 0xc0) == 0x80) {
        cp = ((a & 0x1f) << 6) | (bytes[i + 1] & 0x3f);
        count = 2;
      } else if (a >= 0xe0 && a <= 0xef
          && bytes[i + 1] && bytes[i + 2]
          && (bytes[i + 1] & 0xc0) == 0x80
          && (bytes[i + 2] & 0xc0) == 0x80
          && !(a == 0xe0 && bytes[i + 1] < 0xa0)
          && !(a == 0xed && bytes[i + 1] >= 0xa0)) {
        cp = ((a & 0x0f) << 12) | ((bytes[i + 1] & 0x3f) << 6) | (bytes[i + 2] & 0x3f);
        count = 3;
      } else if (a >= 0xf0 && a <= 0xf4
          && bytes[i + 1] && bytes[i + 2] && bytes[i + 3]
          && (bytes[i + 1] & 0xc0) == 0x80
          && (bytes[i + 2] & 0xc0) == 0x80
          && (bytes[i + 3] & 0xc0) == 0x80
          && !(a == 0xf0 && bytes[i + 1] < 0x90)
          && !(a == 0xf4 && bytes[i + 1] > 0x8f)) {
        cp = ((a & 0x07) << 18) | ((bytes[i + 1] & 0x3f) << 12)
           | ((bytes[i + 2] & 0x3f) << 6) | (bytes[i + 3] & 0x3f);
        count = 4;
      }

      appendWide(output, cp);
      i += count;
    }
    return output;
  }

  void appendUtf8(std::string& output, uint32_t cp) {
    if (cp <= 0x7f) {
      output.push_back(static_cast<char>(cp));
    } else if (cp <= 0x7ff) {
      output.push_back(static_cast<char>(0xc0 | (cp >> 6)));
      output.push_back(static_cast<char>(0x80 | (cp & 0x3f)));
    } else if (cp <= 0xffff) {
      output.push_back(static_cast<char>(0xe0 | (cp >> 12)));
      output.push_back(static_cast<char>(0x80 | ((cp >> 6) & 0x3f)));
      output.push_back(static_cast<char>(0x80 | (cp & 0x3f)));
    } else {
      output.push_back(static_cast<char>(0xf0 | (cp >> 18)));
      output.push_back(static_cast<char>(0x80 | ((cp >> 12) & 0x3f)));
      output.push_back(static_cast<char>(0x80 | ((cp >> 6) & 0x3f)));
      output.push_back(static_cast<char>(0x80 | (cp & 0x3f)));
    }
  }

}
  std::string fromws(const WCHAR* ws) {
    std::string output;
    if (!ws)
      return output;

    for (size_t i = 0; ws[i]; ++i) {
      uint32_t cp = static_cast<uint32_t>(ws[i]);
      if constexpr (sizeof(wchar_t) == 2) {
        if (cp >= 0xd800 && cp <= 0xdbff) {
          uint32_t low = static_cast<uint32_t>(ws[i + 1]);
          if (low >= 0xdc00 && low <= 0xdfff) {
            cp = 0x10000 + ((cp - 0xd800) << 10) + (low - 0xdc00);
            ++i;
          } else {
            cp = 0xfffd;
          }
        } else if (cp >= 0xdc00 && cp <= 0xdfff) {
          cp = 0xfffd;
        }
      }
      if (cp > 0x10ffff || (cp >= 0xd800 && cp <= 0xdfff))
        cp = 0xfffd;
      appendUtf8(output, cp);
    }
    return output;
  }

  void tows(const char* mbs, WCHAR* wcs, size_t wcsLen) {
    if (!wcs || !wcsLen)
      return;

    std::wstring wide = decodeUtf8(mbs);
    size_t count = std::min(wide.size(), wcsLen - 1);
    if constexpr (sizeof(wchar_t) == 2) {
      if (count && count < wide.size()
          && wide[count - 1] >= 0xd800 && wide[count - 1] <= 0xdbff)
        --count;
    }
    std::copy_n(wide.data(), count, wcs);
    wcs[count] = L'\0';
  }

  std::wstring tows(const char* mbs) {
    return decodeUtf8(mbs);
  }

}
