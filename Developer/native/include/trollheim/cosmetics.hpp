#pragma once

#include <string>

namespace RC { struct CStringView; namespace LuaMadeSimple { class Lua; } }

namespace trollheim::cosmetics {
enum class Slot { Hat, Hair, Beard };

// Adds a color to the gnome creation screen.
class Color {
public:
    // mod_id is the installed mod folder name. Saves store id, so never rename it.
    // rgb is written as 0xRRGGBB.
    Color(std::string mod_id, std::string id, Slot slot, unsigned rgb);
    void attach(RC::CStringView name, RC::LuaMadeSimple::Lua& main) const;
private:
    std::string script_;
};
}
