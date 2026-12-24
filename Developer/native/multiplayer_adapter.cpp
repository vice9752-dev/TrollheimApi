#include <Mod/CppUserModBase.hpp>
#include <LuaMadeSimple/LuaMadeSimple.hpp>
#include <trollheim/multiplayer.hpp>
#include <stdexcept>

namespace {
// Decimal escapes keep any version or label text inside its Lua string.
std::string literal(const std::string& text) {
    std::string result = "\"";
    for (const unsigned char c : text) {
        const auto digits = std::to_string(static_cast<unsigned>(c));
        result += '\\' + std::string(3 - digits.size(), '0') + digits;
    }
    return result + '"';
}
}

namespace trollheim::multiplayer {
Declaration::Declaration(std::string mod_id, std::string version, std::string label) {
    constexpr auto letters = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz";
    if (mod_id.empty() || mod_id.size() > 64 || std::string(letters).find(mod_id[0]) == std::string::npos ||
        mod_id.find_first_not_of(std::string(letters) + "0123456789_-") != std::string::npos)
        throw std::invalid_argument("Expected installed mod folder ID");
    if (version.empty() || version.size() > 32) throw std::invalid_argument("Expected a version of up to 32 bytes");
    if (label.size() > 64) throw std::invalid_argument("Expected a label of up to 64 bytes");
    const auto id = literal(mod_id), text = literal(version), name = literal(label.empty() ? mod_id : label);
    // The runtime script reads the pending table if it has not started yet.
    script_ = "if TrollheimDeclareModV1 then TrollheimDeclareModV1(" + id + "," + text + "," + name
        + ") else TrollheimNativeMods = TrollheimNativeMods or {}; TrollheimNativeMods[" + id
        + "] = {version=" + text + ",label=" + name + "} end";
}

void Declaration::attach(RC::CStringView name, RC::LuaMadeSimple::Lua& main) const {
    if (RC::StringViewType(name.data, name.size) != STR("TrollheimRuntime")) return;
    main.execute_string(script_);
}
}
