#pragma once

#include <string>

namespace RC { struct CStringView; namespace LuaMadeSimple { class Lua; } }

namespace trollheim::multiplayer {
// Tells guests that everyone in a lobby should have this mod at the same version.
class Declaration {
public:
    // mod_id is the installed mod folder name. An empty label shows the ID.
    Declaration(std::string mod_id, std::string version, std::string label = {});
    void attach(RC::CStringView name, RC::LuaMadeSimple::Lua& main) const;
private:
    std::string script_;
};
}
