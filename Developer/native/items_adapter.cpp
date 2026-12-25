#include <Mod/CppUserModBase.hpp>
#include <LuaMadeSimple/LuaMadeSimple.hpp>
#include <trollheim/items.hpp>
#include "content_text.hpp"
#include <cstdio>
#include <stdexcept>

namespace trollheim::items {
using detail::literal;
using detail::mod_file;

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
    if (!value.icon.empty() && !mod_file(value.icon, ".png"))
        throw std::invalid_argument("Expected a PNG in your mod folder, such as icons/bundle.png");
    if (!value.model.empty() && !mod_file(value.model, ".glb"))
        throw std::invalid_argument("Expected a GLB in your mod folder, such as models/hat.glb");
    if (!value.garment.empty()) {
        const std::string root = "/Game/TrollheimMods/";
        if (value.garment.size() > 160 || value.garment.size() <= root.size() || value.garment.compare(0, root.size(), root) != 0 ||
            value.garment.find_first_not_of(letters + "0123456789_/") != std::string::npos ||
            value.garment.find("//") != std::string::npos || value.garment.back() == '/')
            throw std::invalid_argument("Expected a cooked model such as /Game/TrollheimMods/CampClothes/SK_CampSmock");
        if (!value.model.empty()) throw std::invalid_argument("Expected either a model or a garment");
    }
    if (value.weight && (*value.weight < 0 || *value.weight > 999))
        throw std::invalid_argument("Expected a weight from 0 to 999");
    if (value.stack && (*value.stack < 1 || *value.stack > 999))
        throw std::invalid_argument("Expected a stack from 1 to 999");
    auto item = "{mod=" + literal(value.mod_id) + ",id=" + literal(value.id) + ",name=" + literal(value.name)
        + ",like=" + literal(value.like);
    if (!value.description.empty()) item += ",description=" + literal(value.description);
    if (!value.flavor.empty()) item += ",flavor=" + literal(value.flavor);
    if (!value.icon.empty()) item += ",icon=" + literal(value.icon);
    if (!value.model.empty()) item += ",model=" + literal(value.model);
    if (!value.garment.empty()) item += ",garment=" + literal(value.garment);
    if (value.weight) item += ",weight=" + std::to_string(*value.weight);
    if (value.stack) item += ",stack=" + std::to_string(*value.stack);
    if (value.color) {
        if (*value.color > 0xFFFFFF) throw std::invalid_argument("Expected a color written as 0xRRGGBB");
        char hex[8];
        std::snprintf(hex, sizeof hex, "#%06X", *value.color);
        item += ",color=" + literal(hex);
    }
    std::string food;
    const auto effect = [&](const char* name, const std::optional<int>& level) {
        if (!level) return;
        if (*level < 0 || *level > 7) throw std::invalid_argument("Expected food effects from 0 to 7");
        food += (food.empty() ? "" : ",") + std::string(name) + "=" + std::to_string(*level);
    };
    effect("hunger", value.food.hunger);
    effect("nourished", value.food.nourished);
    effect("warmth", value.food.warmth);
    effect("cold", value.food.cold);
    effect("burn", value.food.burn);
    effect("trauma", value.food.trauma);
    if (!food.empty()) item += ",food={" + food + "}";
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
