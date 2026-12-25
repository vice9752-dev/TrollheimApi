#pragma once

#include <optional>
#include <string>

namespace RC { struct CStringView; namespace LuaMadeSimple { class Lua; } }

namespace trollheim::items {
struct Definition {
    std::string mod_id; // Installed mod folder name.
    std::string id;     // Letters and digits. Saves depend on it, so never rename it.
    std::string name;   // UTF-8, like the other text.
    std::string like;   // Game material to copy the look and size from, such as Item_TwinedRope.
    std::string description;
    std::string flavor; // Shown in italics below the description.
    std::string icon;   // PNG in your mod folder, such as icons/bundle.png.
    std::optional<int> weight; // Defaults to the copied material's.
    std::optional<int> stack;
};

// Adds a material. Recipes refer to it as "mod_id/id".
class Item {
public:
    explicit Item(const Definition& definition);
    void attach(RC::CStringView name, RC::LuaMadeSimple::Lua& main) const;
private:
    std::string script_;
};
}
