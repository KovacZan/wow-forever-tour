-- What drops sell for, and what Reals buy.
-- Made by tools/build-data.ts from the data of wowforevertour.com. Edit it there, not here.
local _, ns = ...

-- Middle of eight auction houses on the day in ns.Data.checked, in gold. item is the item id, for Auctionator.
ns.Data.goods = {
  { id = "orb", item = 12811, n = "Righteous Orb", price = 3, from = "Scarlet mobs, Stratholme" },
  { id = "living", item = 12803, n = "Living Essence", price = 6.1, from = "Plants, Dire Maul East and West" },
  { id = "mana", item = 13444, n = "Major Mana Potion", price = 1, from = "Quartermaster Zigris always drops 5" },
  { id = "rune", item = 20520, n = "Dark Rune", price = 2.1, from = "Summoners and the six lieutenants, Scholomance" },
  { id = "heal", item = 13446, n = "Major Healing Potion", price = 0.25, from = "Quartermaster Zigris always drops 5" },
  { id = "undeath", item = 12808, n = "Essence of Undeath", price = 0.48, from = "Undead, Stratholme and Scholomance" },
  { id = "herb", item = 13463, n = "Dreamfoil and other herbs", price = 0.4, from = "Lashers, Dire Maul East" },
  { id = "oven", item = 273115, n = "Blueprint: Iron Oven", price = 48, from = "Quartermaster Zigris, 1 kill in 23" },
  { id = "silk", item = 14227, n = "Ironweb Spider Silk", price = 0.95, from = "Spiders, Lower Blackrock Spire" },
  { id = "loom", item = 273124, n = "Blueprint: Loom", price = 12, from = "Baroness Anastari, 1 kill in 15" },
  { id = "forge", item = 273113, n = "Blueprint: Master Forge", price = 30, from = "Golem Lord Argelmach, 1 kill in 22" },
  { id = "mojo", item = 12804, n = "Powerful Mojo", price = 0.77, from = "Trolls, Lower Blackrock Spire" },
}

ns.Data.afterCut = 0.95

ns.Data.shop = {
  {
    id = "crate",
    n = "Damaged Undermine Supply Crate",
    reals = 5,
    price = 5.3,
    ah = false,
    note = "What was in 21 crates opened by Wowhead after December 11, at December 23 prices",
  },
  { id = "leather", n = "Core Leather", reals = 10, price = 0, ah = true },
  { id = "fiery", n = "Fiery Core", reals = 15, price = 0, ah = true },
  { id = "lava", n = "Lava Core", reals = 15, price = 0, ah = true },
  { id = "flask", n = "Flask recipe", reals = 50, price = 0, ah = true },
}

ns.Data.prices = {
  { reals = 125, n = "Trinkets", what = "Adaptive Combat Assistant, Weakness Analyzer, Serenity Field, Defender's Grip Stabilizer" },
  { reals = 100, n = "Class belts", what = "One for each class and role, such as Magician's Cord or Vindicator's Belt" },
  { reals = 75, n = "Rings", what = "Channeler's Ring, Blessed Band of Light, Cutthroat's Signet, Ring of Awareness" },
  { reals = 75, n = "Cloaks", what = "Arcanoweave Cloak, Drape of Recovery, Howler's Furs, Stalwart Cloak" },
  { reals = 50, n = "Idols, totems and librams", what = "For druids, shamans and paladins. Totem of Thunder and Libram of Holy Alacrity cost 15" },
  { reals = 50, n = "Flask recipes", what = "Flask of the Titans, Flask of Supreme Power, Flask of Distilled Wisdom and more" },
  { reals = 15, n = "Fiery Core, Lava Core", what = "Crafting materials you can sell" },
  { reals = 10, n = "Core Leather", what = "Crafting material you can sell" },
  { reals = 5, n = "Damaged Undermine Supply Crate", what = "A surprise, worth about 5 gold on average" },
}

ns.Data.weekly = {
  { id = "curios", n = "Elven Curiosities", p = 0.25, at = { "dme:alzzin-the-wildshaper", "dmw:prince-tortheldrin", "dmn:king-gordok" } },
  {
    id = "legal",
    n = "Blackrock Legal Records",
    p = 0.14,
    at = { "ubrs:general-drakkisath", "lbrs:overlord-wyrmthalak", "brd:emperor-dagran-thaurissan" },
  },
  { id = "plague", n = "Plague Records", p = 0.15, at = { "scholo:darkmaster-gandling", "ud:baron-rivendare", "live:balnazzar" } },
  { id = "titan", n = "Titan Relics", p = 0.15, at = { "st:shade-of-eranikus", "bmh:varrox", "sht:nanaya" } },
}
