#include <Mod/CppUserModBase.hpp>
#include <DynamicOutput/Output.hpp>
#include <trollheim/buildings.hpp>
#include <trollheim/cosmetics.hpp>
#include <trollheim/items.hpp>
#include <trollheim/multiplayer.hpp>
#include <trollheim/recipes.hpp>

namespace {
using namespace trollheim;
// The installed mod folder name. Recipes refer to custom items and buildings as "mod/id".
constexpr auto id = "NativeCampSupplies";

class NativeCampSupplies final : public RC::CppUserModBase {
    // Everyone in a lobby needs this mod, so guests are told if theirs is missing or different.
    multiplayer::Declaration declaration{id, "1.0.0", "Native Camp Supplies"};
    cosmetics::Color beard{id, "Moss", cosmetics::Slot::Beard, 0x5E8C31};
    items::Item bundle{{
        .mod_id = id, .id = "AutumnBundle", .name = "Autumn Bundle", .like = "Item_TwinedRope",
        .description = "Build a wall with it.", .flavor = "Smells of rain and old leaves.",
        .icon = "icons/autumn-bundle.png", .weight = 1, .stack = 10}};
    buildings::Building wall{{
        .mod_id = id, .id = "BundleWall", .name = "Bundle Wall", .like = "Tile_T_F_Wall",
        .description = "A wall that costs one Autumn Bundle.", .icon = "icons/autumn-bundle.png"}};
    recipes::Recipe make_bundle{{
        .mod_id = id, .id = "AutumnBundle", .output = "NativeCampSupplies/AutumnBundle",
        .inputs = {{"Item_KirskalLeaf", 2}}, .like = "Recipe_ImprovisedBandage"}};
    recipes::Recipe make_wall{{
        .mod_id = id, .id = "BundleWall", .output = "NativeCampSupplies/BundleWall",
        .inputs = {{"NativeCampSupplies/AutumnBundle", 1}}, .like = "Recipe_T_Fireplace"}};

public:
    NativeCampSupplies() {
        ModName = STR("NativeCampSupplies");
        // Each attach waits for the runtime and ignores other mods.
        register_on_lua_start([](RC::CppUserModBase* mod, RC::CStringView name, auto&, auto& main, auto&, RC::LuaMadeSimple::Lua*) {
            const auto& self = *static_cast<NativeCampSupplies*>(mod);
            self.declaration.attach(name, main);
            self.beard.attach(name, main);
            self.bundle.attach(name, main);
            self.wall.attach(name, main);
            self.make_bundle.attach(name, main);
            self.make_wall.attach(name, main);
            if (RC::StringViewType(name.data, name.size) == STR("TrollheimRuntime"))
                RC::Output::send(STR("[NativeCampSupplies] Handed everything to the runtime\n"));
        });
    }
};
}
extern "C" __declspec(dllexport) RC::CppUserModBase* start_mod() { return new NativeCampSupplies(); }
extern "C" __declspec(dllexport) void uninstall_mod(RC::CppUserModBase* mod) { delete mod; }
