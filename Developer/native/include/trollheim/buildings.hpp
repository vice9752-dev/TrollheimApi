#pragma once

#include <string>

namespace RC { struct CStringView; namespace LuaMadeSimple { class Lua; } }

namespace trollheim::buildings {
struct Definition {
    std::string mod_id; // Installed mod folder name.
    std::string id;     // Letters and digits. Saves depend on it, so never rename it.
    std::string name;   // UTF-8, like the other text.
    std::string like;   // Game furniture, seat, crafting station, wall or floor to copy, such as Tile_Table_1x1_01.
    std::string description;
    std::string flavor; // Shown in italics below the description.
    std::string icon;   // PNG in your mod folder, such as icons/table.png.
    std::string model;  // GLB in your mod folder, such as models/stool.glb.
};

// Adds a building. A recipe with the output "mod_id/id" puts it in the building menu.
class Building {
public:
    explicit Building(const Definition& definition);
    void attach(RC::CStringView name, RC::LuaMadeSimple::Lua& main) const;
private:
    std::string script_;
};
}
