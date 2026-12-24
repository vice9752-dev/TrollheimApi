#include <Mod/CppUserModBase.hpp>
#include <LuaMadeSimple/LuaMadeSimple.hpp>
#include <trollheim/recipes.hpp>
#include <set>
#include <stdexcept>

namespace trollheim::recipes {
Recipe::Recipe(const Definition& value) {
    const std::string letters = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz";
    const auto valid = [&](const std::string& text, std::size_t limit, const char* extra) {
        return !text.empty() && text.size() <= limit && letters.find(text[0]) != std::string::npos &&
            text.find_first_not_of(letters + "0123456789" + extra) == std::string::npos;
    };
    const auto named = [&](const std::string& text, const std::string& prefix) {
        return text.size() > prefix.size() && text.compare(0, prefix.size(), prefix) == 0 && valid(text, 96, "_");
    };
    // Custom items are written as "mod/id".
    const auto item = [&](const std::string& text) {
        const auto slash = text.find('/');
        if (slash == std::string::npos) return named(text, "Item_");
        return valid(text.substr(0, slash), 64, "_-") && valid(text.substr(slash + 1), 32, "");
    };
    const auto counted = [](int amount) { return amount >= 1 && amount <= 999; };
    if (!valid(value.mod_id, 64, "_-")) throw std::invalid_argument("Expected installed mod folder ID");
    if (!valid(value.id, 32, "")) throw std::invalid_argument("Expected a recipe ID of up to 32 letters and digits");
    if (!item(value.output)) throw std::invalid_argument("Expected an output like Item_MossCloak");
    if (!counted(value.amount)) throw std::invalid_argument("Expected an amount from 1 to 999");
    if (!named(value.like, "Recipe_")) throw std::invalid_argument("Expected a game recipe such as Recipe_ImprovisedBandage");
    if (value.inputs.empty() || value.inputs.size() > 5) throw std::invalid_argument("Expected one to five inputs");
    std::set<std::string> seen;
    std::string inputs;
    for (const auto& input : value.inputs) {
        if (!item(input.item) || !counted(input.amount) || !seen.insert(input.item).second)
            throw std::invalid_argument("Expected different input items with amounts from 1 to 999");
        inputs += "[\"" + input.item + "\"]=" + std::to_string(input.amount) + ",";
    }
    const char* unlock = nullptr;
    switch (value.unlock) {
    case Unlock::Start: unlock = "start"; break;
    case Unlock::Ingredients: unlock = "ingredients"; break;
    }
    if (!unlock) throw std::invalid_argument("Expected a start or ingredients unlock");
    // The checks above leave no characters that need escaping.
    const auto recipe = "{mod=\"" + value.mod_id + "\",id=\"" + value.id + "\",output=\"" + value.output
        + "\",amount=" + std::to_string(value.amount) + ",inputs={" + inputs + "},like=\"" + value.like
        + "\",unlock=\"" + unlock + "\"}";
    // The runtime script reads the pending list if it has not started yet.
    script_ = "if TrollheimAddRecipeV1 then TrollheimAddRecipeV1(" + recipe
        + ") else TrollheimNativeRecipes = TrollheimNativeRecipes or {}; "
          "TrollheimNativeRecipes[#TrollheimNativeRecipes+1] = " + recipe + " end";
}

void Recipe::attach(RC::CStringView name, RC::LuaMadeSimple::Lua& main) const {
    if (RC::StringViewType(name.data, name.size) != STR("TrollheimRuntime")) return;
    main.execute_string(script_);
}
}
