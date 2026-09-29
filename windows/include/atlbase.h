#pragma once
#include <windows.h>
#include <string>

class CW2A {
private:
    std::string m_str;
public:
    CW2A(LPCWSTR psz, UINT cp = CP_ACP) {
        if (psz) {
            int len = WideCharToMultiByte(cp, 0, psz, -1, nullptr, 0, nullptr, nullptr);
            if (len > 1) {
                m_str.resize(len - 1);
                WideCharToMultiByte(cp, 0, psz, -1, &m_str[0], len, nullptr, nullptr);
            }
        }
    }
    operator const char*() const { return m_str.c_str(); }
};
