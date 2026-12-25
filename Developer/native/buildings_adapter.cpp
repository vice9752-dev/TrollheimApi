#include <Mod/CppUserModBase.hpp>
#include <LuaMadeSimple/LuaMadeSimple.hpp>
#include <trollheim/buildings.hpp>
#include "content_text.hpp"
#include <stdexcept>

namespace trollheim::buildings {
using detail::literal;
using detail::mod_file;

Building::Building(const Definition& value) {
    const std::string letters = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz";
    const auto valid = [&](const std::string& text, std::size_t limit, const char* extra) {
        return !text.empty() && text.size() <= limit && letters.find(text[0]) != std::string::npos &&
            text.find_first_not_of(letters + "0123456789" + extra) == std::string::npos;
    };
    if (!valid(value.mod_id, 64, "_-")) throw std::invalid_argument("Expected installed mod folder ID");
    if (!valid(value.id, 32, "")) throw std::invalid_argument("Expected a building ID of up to 32 letters and digits");
    if (value.name.empty() || value.name.size() > 48) throw std::invalid_argument("Expected a name of up to 48 bytes");
    if (value.description.size() > 240 || value.flavor.size() > 240)
        throw std::invalid_argument("Expected text of up to 240 bytes");
    if (value.like.size() < 6 || value.like.compare(0, 5, "Tile_") != 0 || !valid(value.like, 96, "_"))
        throw std::invalid_argument("Expected a game building such as Tile_Table_1x1_01");
    if (!value.icon.empty() && !mod_file(value.icon, ".png"))
        throw std::invalid_argument("Expected a PNG in your mod folder, such as icons/table.png");
    if (!value.model.empty() && !mod_file(value.model, ".glb"))
        throw std::invalid_argument("Expected a GLB in your mod folder, such as models/stool.glb");
    auto building = "{mod=" + literal(value.mod_id) + ",id=" + literal(value.id) + ",name=" + literal(value.name)
        + ",like=" + literal(value.like);
    if (!value.description.empty()) building += ",description=" + literal(value.description);
    if (!value.flavor.empty()) building += ",flavor=" + literal(value.flavor);
    if (!value.icon.empty()) building += ",icon=" + literal(value.icon);
    if (!value.model.empty()) building += ",model=" + literal(value.model);
    building += "}";
    // The runtime script reads the pending list if it has not started yet.
    script_ = "if TrollheimAddBuildingV1 then TrollheimAddBuildingV1(" + building
        + ") else TrollheimNativeBuildings = TrollheimNativeBuildings or {}; "
          "TrollheimNativeBuildings[#TrollheimNativeBuildings+1] = " + building + " end";
}

void Building::attach(RC::CStringView name, RC::LuaMadeSimple::Lua& main) const {
    if (RC::StringViewType(name.data, name.size) != STR("TrollheimRuntime")) return;
    main.execute_string(script_);
}
}
