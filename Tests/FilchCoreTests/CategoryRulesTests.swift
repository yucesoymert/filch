import Testing
@testable import FilchCore

@Test func aChosenCategoryCoversTheStoreHoweverItIsSpelled() {
    var rules = CategoryRules()
    rules["Pokémon GO"] = "Games"
    #expect(rules["Pokemon Go"] == "Games" && rules["Snapchat+"] == nil)
    #expect(rules["Snapchat+ + Pokémon GO"] == nil) // the other store wasn't called a game
    rules["Snapchat+"] = "Games"
    #expect(rules["Snapchat+ + Pokémon GO"] == "Games" && !rules.isOwn("Snapchat+ + Pokémon GO"))
    rules["Snapchat+ + Pokémon GO"] = "Other"        // its own rule wins
    #expect(rules["Snapchat+ + Pokémon GO"] == "Other" && rules["Pokémon GO"] == "Games")

    #expect(CategoryRules(rawValue: rules.rawValue) == rules) // survives a restart
    rules["Pokemon GO"] = nil
    #expect(rules["Pokémon GO"] == nil)
    #expect(CategoryRules(rawValue: "not json") == CategoryRules())
}

@Test func aNewCategoryKeepsItsColorAndLeavesWithItsLastStore() {
    var rules = CategoryRules()
    rules["Vet"] = "  Pets "
    rules["Gym"] = "Sport"
    #expect(rules["Vet"] == "Pets" && rules.slot(of: "Pets") == 0 && rules.slot(of: "Sport") == 1)
    #expect(rules.categories == CategoryRules.builtIn.dropLast() + ["Pets", "Sport", "Other"])
    rules["Pet Shop"] = "pets"                        // the one there already is
    rules["Arcade"] = "games"                         // and no second Games
    #expect(rules["Pet Shop"] == "Pets" && rules["Arcade"] == "Games" && rules.slot(of: "Games") == nil)
    rules["Vet"] = "  "                               // blank: nothing happens
    #expect(rules["Vet"] == "Pets")

    rules["Vet"] = nil
    rules["Pet Shop"] = "Shopping"
    #expect(rules.slot(of: "Pets") == nil && rules.slot(of: "Sport") == 1) // Sport isn't repainted
    #expect(CategoryRules(rawValue: rules.rawValue) == rules)
}
