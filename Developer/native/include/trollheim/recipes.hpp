#pragma once

#include <string>
#include <vector>

namespace RC { struct CStringView; namespace LuaMadeSimple { class Lua; } }

namespace trollheim::recipes {
enum class Unlock { Start, Ingredients };

struct Input {
    std::string item;
    int amount;
};

struct Definition {
    std::string mod_id; // Installed mod folder name.
    std::string id;     // Letters and digits. Never rename it.
    std::string output; // Item to make, such as Item_MossCloak or a custom item or building as mod/id.
    std::vector<Input> inputs; // One to five different items.
    std::string like;   // Game recipe whose stations and craft time to use.
    int amount = 1;
    Unlock unlock = Unlock::Start;
};

// Adds a recipe for a game item or one from trollheim::items or trollheim::buildings.
class Recipe {
public:
    explicit Recipe(const Definition& definition);
    void attach(RC::CStringView name, RC::LuaMadeSimple::Lua& main) const;
private:
    std::string script_;
};
}
