#pragma once

#include <algorithm>
#include <string>

namespace trollheim::detail {
// Decimal escapes keep any text inside its Lua string.
inline std::string literal(const std::string& text) {
    std::string result = "\"";
    for (const unsigned char c : text) {
        const auto digits = std::to_string(static_cast<unsigned>(c));
        result += '\\' + std::string(3 - digits.size(), '0') + digits;
    }
    return result + '"';
}

// The path is joined to the mod's folder, so it must not lead out of it.
inline bool mod_file(const std::string& path, const std::string& ending) {
    const std::string first = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_";
    if (path.size() > 96 || path.size() < 5) return false;
    auto last = path.substr(path.size() - 4);
    for (auto& c : last) if (c >= 'A' && c <= 'Z') c = static_cast<char>(c - 'A' + 'a');
    if (last != ending) return false;
    for (std::size_t start = 0; start <= path.size();) {
        const auto end = std::min(path.find('/', start), path.size());
        const auto name = path.substr(start, end - start);
        if (name.empty() || first.find(name[0]) == std::string::npos ||
            name.find_first_not_of(first + "-.") != std::string::npos) return false;
        start = end + 1;
    }
    return true;
}
}
