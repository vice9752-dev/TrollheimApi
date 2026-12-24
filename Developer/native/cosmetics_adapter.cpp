#include <Mod/CppUserModBase.hpp>
#include <LuaMadeSimple/LuaMadeSimple.hpp>
#include <trollheim/cosmetics.hpp>
#include <cstdio>
#include <stdexcept>

namespace trollheim::cosmetics {
Color::Color(std::string mod_id, std::string id, Slot slot, unsigned rgb) {
    const std::string letters = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz";
    const auto valid = [&](const std::string& text, std::size_t limit, const char* extra) {
        return !text.empty() && text.size() <= limit && letters.find(text[0]) != std::string::npos &&
            text.find_first_not_of(letters + "0123456789" + extra) == std::string::npos;
    };
    if (!valid(mod_id, 64, "_-")) throw std::invalid_argument("Expected installed mod folder ID");
    if (!valid(id, 32, "")) throw std::invalid_argument("Expected a color ID of up to 32 letters and digits");
    if (rgb > 0xFFFFFF) throw std::invalid_argument("Expected a color written as 0xRRGGBB");
    const char* place = nullptr;
    switch (slot) {
    case Slot::Hat: place = "hat"; break;
    case Slot::Hair: place = "hair"; break;
    case Slot::Beard: place = "beard"; break;
    }
    if (!place) throw std::invalid_argument("Expected a hat, hair or beard slot");
    char hex[8];
    std::snprintf(hex, sizeof hex, "#%06X", rgb);
    // The checks above leave no characters that need escaping.
    const auto values = "\"" + mod_id + "\",\"" + id + "\",\"" + place + "\",\"" + hex + "\"";
    // The runtime script reads the pending list if it has not started yet.
    script_ = "if TrollheimAddColorV1 then TrollheimAddColorV1(" + values
        + ") else TrollheimNativeColors = TrollheimNativeColors or {}; "
          "TrollheimNativeColors[#TrollheimNativeColors+1] = {" + values + "} end";
}

void Color::attach(RC::CStringView name, RC::LuaMadeSimple::Lua& main) const {
    if (RC::StringViewType(name.data, name.size) != STR("TrollheimRuntime")) return;
    main.execute_string(script_);
}
}
