#pragma once

#include <optional>
#include <string>

namespace RC { struct CStringView; namespace LuaMadeSimple { class Lua; } }

namespace trollheim::items {
// Strength of each effect, from 0 (none) to 7 (strongest). Unset ones stay as in the copied food.
struct Food {
    std::optional<int> hunger;
    std::optional<int> nourished;
    std::optional<int> warmth;
    std::optional<int> cold;
    std::optional<int> burn;
    std::optional<int> trauma;
};

struct Definition {
    std::string mod_id; // Installed mod folder name.
    std::string id;     // Letters and digits. Saves depend on it, so never rename it.
    std::string name;   // UTF-8, like the other text.
    std::string like;   // Game material, food, tool or garment to copy, such as Item_TwinedRope.
    std::string description;
    std::string flavor; // Shown in italics below the description.
    std::string icon;   // PNG in your mod folder, such as icons/bundle.png.
    std::string model;  // GLB in your mod folder, such as models/hat.glb. Only when like is a hat.
    // Cooked model with bones, such as /Game/TrollheimMods/CampClothes/SK_CampSmock. Only when like is a garment.
    std::string garment;
    std::optional<int> weight; // Defaults to the copied item's.
    std::optional<int> stack;
    std::optional<unsigned> color; // 0xRRGGBB, only when like is a garment with a color.
    Food food; // Only when like is a food.
};

// Adds a material, food, tool or garment. Recipes refer to it as "mod_id/id".
class Item {
public:
    explicit Item(const Definition& definition);
    void attach(RC::CStringView name, RC::LuaMadeSimple::Lua& main) const;
private:
    std::string script_;
};
}
