#include <Mod/CppUserModBase.hpp>
#include <LuaMadeSimple/LuaMadeSimple.hpp>
#include <trollheim/items.hpp>
#include <algorithm>
#include <stdexcept>

namespace {
// Decimal escapes keep any text inside its Lua string.
std::string literal(const std::string& text) {
    std::string result = "\"";
    for (const unsigned char c : text) {
        const auto digits = std::to_string(static_cast<unsigned>(c));
        result += '\\' + std::string(3 - digits.size(), '0') + digits;
    }
    return result + '"';
}

// The path is joined to the mod's folder, so it must not lead out of it.
bool icon_path(const std::string& path) {
    const std::string first = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_";
    if (path.size() > 96 || path.size() < 5) return false;
    const auto ending = path.substr(path.size() - 4);
    if (ending != ".png" && ending != ".PNG") return false;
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

namespace trollheim::items {
Item::Item(const Definition& value) {
    const std::string letters = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz";
    const auto valid = [&](const std::string& text, std::size_t limit, const char* extra) {
        return !text.empty() && text.size() <= limit && letters.find(text[0]) != std::string::npos &&
            text.find_first_not_of(letters + "0123456789" + extra) == std::string::npos;
    };
    if (!valid(value.mod_id, 64, "_-")) throw std::invalid_argument("Expected installed mod folder ID");
    if (!valid(value.id, 32, "")) throw std::invalid_argument("Expected an item ID of up to 32 letters and digits");
    if (value.name.empty() || value.name.size() > 48) throw std::invalid_argument("Expected a name of up to 48 bytes");
    if (value.description.size() > 240 || value.flavor.size() > 240)
        throw std::invalid_argument("Expected text of up to 240 bytes");
    if (value.like.size() < 6 || value.like.compare(0, 5, "Item_") != 0 || !valid(value.like, 96, "_"))
        throw std::invalid_argument("Expected a game item such as Item_TwinedRope");
    if (!value.icon.empty() && !icon_path(value.icon))
        throw std::invalid_argument("Expected a PNG in your mod folder, such as icons/bundle.png");
    if (value.weight && (*value.weight < 0 || *value.weight > 999))
        throw std::invalid_argument("Expected a weight from 0 to 999");
    if (value.stack && (*value.stack < 1 || *value.stack > 999))
        throw std::invalid_argument("Expected a stack from 1 to 999");
    auto item = "{mod=" + literal(value.mod_id) + ",id=" + literal(value.id) + ",name=" + literal(value.name)
        + ",like=" + literal(value.like);
    if (!value.description.empty()) item += ",description=" + literal(value.description);
    if (!value.flavor.empty()) item += ",flavor=" + literal(value.flavor);
    if (!value.icon.empty()) item += ",icon=" + literal(value.icon);
    if (value.weight) item += ",weight=" + std::to_string(*value.weight);
    if (value.stack) item += ",stack=" + std::to_string(*value.stack);
    item += "}";
    // The runtime script reads the pending list if it has not started yet.
    script_ = "if TrollheimAddItemV1 then TrollheimAddItemV1(" + item
        + ") else TrollheimNativeItems = TrollheimNativeItems or {}; "
          "TrollheimNativeItems[#TrollheimNativeItems+1] = " + item + " end";
}

void Item::attach(RC::CStringView name, RC::LuaMadeSimple::Lua& main) const {
    if (RC::StringViewType(name.data, name.size) != STR("TrollheimRuntime")) return;
    main.execute_string(script_);
}
}
