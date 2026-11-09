//! Authentic 1984 BBC Micro Elite Procedural Galaxy & Market Generator.

pub const BASE_SEED: (u16, u16, u16) = (0x5A4A, 0x0248, 0xB753);

pub const PAIRS: &[u8] =
    b"..LEXEGEZACEBISOUSESARMAINDIREA.ERATENBERALAVETIEDORQUANTEISRION";

pub const PAIRS0: &[u8] = b"ABOUSEITILETSTONLONUTHNO..LEXEGEZACEBISOUSESARMAINDIREA.ERATENBERALAVETIEDORQUANTEISRION";

pub const GOV_NAMES: [&str; 8] = [
    "Anarchy",
    "Feudal",
    "Multi-government",
    "Dictatorship",
    "Communist",
    "Confederacy",
    "Democracy",
    "Corporate State",
];

pub const ECON_NAMES: [&str; 8] = [
    "Rich Industrial",
    "Average Industrial",
    "Poor Industrial",
    "Mainly Industrial",
    "Mainly Agricultural",
    "Rich Agricultural",
    "Average Agricultural",
    "Poor Agricultural",
];

#[derive(Clone, Copy, Debug)]
pub struct CommodityType {
    pub name: &'static str,
    pub base_price: i32,
    pub gradient: i32,
    pub base_quant: i32,
    pub mask: i32,
    pub units: u8, // 0 = t, 1 = kg, 2 = g
}

impl CommodityType {
    pub fn unit_str(&self) -> &'static str {
        match self.units {
            0 => "t",
            1 => "kg",
            _ => "g",
        }
    }
}

pub const COMMODITIES: [CommodityType; 17] = [
    CommodityType { name: "Food", base_price: 19, gradient: -2, base_quant: 6, mask: 0x01, units: 0 },
    CommodityType { name: "Textiles", base_price: 20, gradient: -1, base_quant: 10, mask: 0x03, units: 0 },
    CommodityType { name: "Radioactives", base_price: 65, gradient: -3, base_quant: 2, mask: 0x07, units: 0 },
    CommodityType { name: "Slaves", base_price: 40, gradient: -5, base_quant: 226, mask: 0x1F, units: 0 },
    CommodityType { name: "Liquor/Wines", base_price: 83, gradient: -5, base_quant: 251, mask: 0x0F, units: 0 },
    CommodityType { name: "Luxuries", base_price: 196, gradient: 8, base_quant: 54, mask: 0x03, units: 0 },
    CommodityType { name: "Narcotics", base_price: 235, gradient: 29, base_quant: 8, mask: 0x78, units: 0 },
    CommodityType { name: "Computers", base_price: 154, gradient: 14, base_quant: 56, mask: 0x03, units: 0 },
    CommodityType { name: "Machinery", base_price: 117, gradient: 6, base_quant: 40, mask: 0x07, units: 0 },
    CommodityType { name: "Alloys", base_price: 78, gradient: 1, base_quant: 17, mask: 0x1F, units: 0 },
    CommodityType { name: "Firearms", base_price: 124, gradient: 13, base_quant: 29, mask: 0x07, units: 0 },
    CommodityType { name: "Furs", base_price: 176, gradient: -9, base_quant: 220, mask: 0x3F, units: 0 },
    CommodityType { name: "Minerals", base_price: 32, gradient: -1, base_quant: 53, mask: 0x03, units: 0 },
    CommodityType { name: "Gold", base_price: 97, gradient: -1, base_quant: 66, mask: 0x07, units: 1 },
    CommodityType { name: "Platinum", base_price: 171, gradient: -2, base_quant: 55, mask: 0x1F, units: 1 },
    CommodityType { name: "Gem-Stones", base_price: 45, gradient: -1, base_quant: 250, mask: 0x0F, units: 2 },
    CommodityType { name: "Alien Items", base_price: 53, gradient: 15, base_quant: 192, mask: 0x07, units: 0 },
];

pub const DESC_LIST: [[&str; 5]; 36] = [
    ["fabled", "notable", "well known", "famous", "noted"],
    ["very", "mildly", "most", "reasonably", ""],
    ["ancient", "\u{95}", "great", "vast", "pink"],
    ["\u{9E} \u{9D} plantations", "mountains", "\u{9C}", "\u{94} forests", "oceans"],
    ["shyness", "silliness", "mating traditions", "loathing of \u{86}", "love for \u{86}"],
    ["food blenders", "tourists", "poetry", "discos", "\u{8E}"],
    ["talking tree", "crab", "bat", "lobst", "\u{B2}"],
    ["beset", "plagued", "ravaged", "cursed", "scourged"],
    ["\u{96} civil war", "\u{9B} \u{98} \u{99}s", "a \u{9B} disease", "\u{96} earthquakes", "\u{96} solar activity"],
    ["its \u{83} \u{84}", "the \u{B1} \u{98} \u{99}", "its inhabitants' \u{9A} \u{85}", "\u{A1}", "its \u{8D} \u{8E}"],
    ["juice", "brandy", "water", "brew", "gargle blasters"],
    ["\u{B2}", "\u{99} \u{9E}", "\u{99} \u{9F}", "\u{99} \u{9B}", "\u{9B} \u{9E}"],
    ["fabulous", "exotic", "hoopy", "unusual", "exciting"],
    ["cuisine", "night life", "casinos", "sit coms", " \u{A1} "],
    ["\u{B0}", "The planet \u{B0}", "The world \u{B0}", "This planet", "This world"],
    ["n unremarkable", " boring", " dull", " tedious", " revolting"],
    ["planet", "world", "place", "little planet", "dump"],
    ["wasp", "moth", "grub", "ant", "\u{B2}"],
    ["poet", "arts graduate", "yak", "snail", "slug"],
    ["tropical", "dense", "rain", "impenetrable", "exuberant"],
    ["funny", "weird", "unusual", "strange", "peculiar"],
    ["frequent", "occasional", "unpredictable", "dreadful", "deadly"],
    ["\u{82} \u{81} for \u{8A}", "\u{82} \u{81} for \u{8A} and \u{8A}", "\u{88} by \u{89}", "\u{82} \u{81} for \u{8A} but \u{88} by \u{89}", "a\u{90} \u{91}"],
    ["\u{9B}", "mountain", "edible", "tree", "spotted"],
    ["\u{9F}", "\u{A0}", "\u{87}oid", "\u{93}", "\u{92}"],
    ["ancient", "exceptional", "eccentric", "ingrained", "\u{95}"],
    ["killer", "deadly", "evil", "lethal", "vicious"],
    ["parking meters", "dust clouds", "ice bergs", "rock formations", "volcanoes"],
    ["plant", "tulip", "banana", "corn", "\u{B2}weed"],
    ["\u{B2}", "\u{B1} \u{B2}", "\u{B1} \u{9B}", "inhabitant", "\u{B1} \u{B2}"],
    ["shrew", "beast", "bison", "snake", "wolf"],
    ["leopard", "cat", "monkey", "goat", "fish"],
    ["\u{8C} \u{8B}", "\u{B1} \u{9F} \u{A2}", "its \u{8D} \u{A0} \u{A2}", "\u{A3} \u{A4}", "\u{8C} \u{8B}"],
    ["meat", "cutlet", "steak", "burgers", "soup"],
    ["ice", "mud", "Zero-G", "vacuum", "\u{B1} ultra"],
    ["hockey", "cricket", "karate", "polo", "tennis"],
];

pub fn tweak_seed(s: (u16, u16, u16)) -> (u16, u16, u16) {
    let temp = s.0.wrapping_add(s.1).wrapping_add(s.2);
    (s.1, s.2, temp)
}

fn twist_word(x: u16) -> u16 {
    let xh = (x >> 8) & 0xFF;
    let xl = x & 0xFF;
    let new_hi = ((xh << 1) | (xl >> 7)) & 0xFF;
    let new_lo = ((xl << 1) | ((xh >> 7) & 0x01)) & 0xFF;
    (new_hi << 8) | new_lo
}

pub fn get_galaxy_seed(galaxy_num: u8) -> (u16, u16, u16) {
    let mut s = BASE_SEED;
    let turns = (galaxy_num.saturating_sub(1)) & 7;
    for _ in 0..turns {
        s = (twist_word(s.0), twist_word(s.1), twist_word(s.2));
    }
    s
}

#[derive(Clone, Debug)]
pub struct PlanetarySystem {
    pub index: usize,
    pub galaxy_num: u8,
    pub seed: (u16, u16, u16),
    pub x: u16,
    pub y: u16,
    pub govtype: u16,
    pub economy: u16,
    pub techlevel: u16,
    pub population: u16,
    pub productivity: u32,
    pub radius: u32,
    pub goatsoupseed: (u8, u8, u8, u8),
    pub name: String,
    pub species: String,
    pub description: String,
}

impl PlanetarySystem {
    pub fn from_seed(index: usize, galaxy_num: u8, seed: (u16, u16, u16)) -> Self {
        let (mut w0, mut w1, mut w2) = seed;
        let x = w1 >> 8;
        let y = w0 >> 8;
        let govtype = (w1 >> 3) & 7;
        let mut economy = (w0 >> 8) & 7;
        if govtype <= 1 {
            economy |= 2;
        }
        let mut techlevel = ((w1 >> 8) & 3) + (economy ^ 7);
        techlevel += govtype >> 1;
        if (govtype & 1) == 1 {
            techlevel += 1;
        }
        let population = 4 * techlevel + economy + govtype + 1;
        let productivity = (((economy ^ 7) + 3) as u32) * ((govtype + 4) as u32) * (population as u32) * 8;
        let radius = (256 * (((w2 >> 8) & 15) + 11) + x) as u32;

        let goatsoupseed = (
            (w1 & 0xFF) as u8,
            ((w1 >> 8) & 0xFF) as u8,
            (w2 & 0xFF) as u8,
            ((w2 >> 8) & 0xFF) as u8,
        );

        let longname = (w0 & 0x40) != 0;
        let mut chars = String::new();
        let num_pairs = if longname { 4 } else { 3 };
        for _ in 0..num_pairs {
            let pair_idx = (2 * ((w2 >> 8) & 0x1F)) as usize;
            let (w0_n, w1_n, w2_n) = tweak_seed((w0, w1, w2));
            w0 = w0_n;
            w1 = w1_n;
            w2 = w2_n;
            let c1 = PAIRS[pair_idx] as char;
            let c2 = PAIRS[pair_idx + 1] as char;
            if c1 != '.' {
                chars.push(c1);
            }
            if c2 != '.' {
                chars.push(c2);
            }
        }

        let name = chars;
        let species = generate_species(seed);
        let description = generate_goat_soup(&name, goatsoupseed);

        Self {
            index,
            galaxy_num,
            seed,
            x,
            y,
            govtype,
            economy,
            techlevel,
            population,
            productivity,
            radius,
            goatsoupseed,
            name,
            species,
            description,
        }
    }

    pub fn display_tech_level(&self) -> u16 {
        self.techlevel + 1
    }

    pub fn government_name(&self) -> &'static str {
        GOV_NAMES[self.govtype as usize]
    }

    pub fn economy_name(&self) -> &'static str {
        ECON_NAMES[self.economy as usize]
    }
}

fn generate_species(seed: (u16, u16, u16)) -> String {
    let (_w0, w1, w2) = seed;
    if (w2 & 0x80) == 0 {
        return "Human Colonials".to_string();
    }

    let adj1_list = ["Large ", "Fierce ", "Small "];
    let adj2_list = ["Green ", "Red ", "Yellow ", "Blue ", "Black ", "Harmless "];
    let adj3_list = ["Slimy ", "Bug-Eyed ", "Horned ", "Bony ", "Fat ", "Furry "];
    let noun_list = ["Rodents", "Frogs", "Lizards", "Lobsters", "Birds", "Humanoids", "Felines", "Insects"];

    let mut desc = String::new();
    let a1 = ((w2 >> 10) & 3) as usize;
    if a1 < adj1_list.len() {
        desc.push_str(adj1_list[a1]);
    }
    let a2 = ((w2 >> 12) & 7) as usize;
    if a2 < adj2_list.len() {
        desc.push_str(adj2_list[a2]);
    }
    let a3 = (((w1 ^ w2) >> 8) & 7) as usize;
    if a3 < adj3_list.len() {
        desc.push_str(adj3_list[a3]);
    }
    let noun_idx = (((w1 >> 8) + a3 as u16) & 7) as usize;
    desc.push_str(noun_list[noun_idx]);
    desc
}

fn gen_rnd_number(rnd: &mut [u8; 4]) -> u8 {
    let a = ((rnd[0] as u16) << 1) & 0xFF;
    let mut x = (rnd[0] as u16) + (rnd[2] as u16);
    if rnd[0] > 127 {
        x += 1;
    }
    rnd[0] = (x & 0xFF) as u8;
    rnd[2] = a as u8;

    let a2 = x >> 8;
    let x2 = (rnd[1] as u16) + (rnd[3] as u16) + a2;
    rnd[1] = (x2 & 0xFF) as u8;
    rnd[3] = rnd[2];
    rnd[0]
}

fn capitalize_word(s: &str) -> String {
    let mut c = s.chars();
    match c.next() {
        None => String::new(),
        Some(f) => f.to_uppercase().collect::<String>() + &c.as_str().to_lowercase(),
    }
}

fn generate_goat_soup(planet_name: &str, gs_seed: (u8, u8, u8, u8)) -> String {
    let mut rnd = [gs_seed.0, gs_seed.1, gs_seed.2, gs_seed.3];

    fn expand(source: &str, rnd: &mut [u8; 4], planet_name: &str) -> String {
        let mut out = String::new();
        for ch in source.chars() {
            let code = ch as u32;
            if code < 0x80 {
                out.push(ch);
            } else if (0x81..=0xA4).contains(&code) {
                let r = gen_rnd_number(rnd);
                let idx = (if r >= 0x33 { 1 } else { 0 })
                    + (if r >= 0x66 { 1 } else { 0 })
                    + (if r >= 0x99 { 1 } else { 0 })
                    + (if r >= 0xCC { 1 } else { 0 });
                let chosen = DESC_LIST[(code - 0x81) as usize][idx];
                out.push_str(&expand(chosen, rnd, planet_name));
            } else if code == 0xB0 {
                out.push_str(&capitalize_word(planet_name));
            } else if code == 0xB1 {
                let pname = capitalize_word(planet_name);
                let trimmed = pname.trim_end_matches(['e', 'i', 'E', 'I']);
                out.push_str(trimmed);
                out.push_str("ian");
            } else if code == 0xB2 {
                let length = (gen_rnd_number(rnd) & 3) + 1;
                let mut rname = String::new();
                for _ in 0..length {
                    let p = (2 * (gen_rnd_number(rnd) & 0x3E)) as usize;
                    if p + 1 < PAIRS0.len() {
                        let c1 = PAIRS0[p] as char;
                        let c2 = PAIRS0[p + 1] as char;
                        if c1 != '.' {
                            rname.push(c1);
                        }
                        if c2 != '.' {
                            rname.push(c2);
                        }
                    }
                }
                out.push_str(&capitalize_word(&rname));
            }
        }
        out
    }

    let raw = expand("\u{8F} is \u{97}.", &mut rnd, planet_name);
    let mut chars = raw.chars();
    match chars.next() {
        None => raw,
        Some(f) => f.to_uppercase().collect::<String>() + chars.as_str(),
    }
}

pub fn build_galaxy(galaxy_num: u8) -> Vec<PlanetarySystem> {
    let mut s = get_galaxy_seed(galaxy_num);
    let mut systems = Vec::with_capacity(256);
    for idx in 0..256 {
        systems.push(PlanetarySystem::from_seed(idx, galaxy_num, s));
        for _ in 0..4 {
            s = tweak_seed(s);
        }
    }
    systems
}

pub fn distance_between(sys_a: &PlanetarySystem, sys_b: &PlanetarySystem) -> i32 {
    let dx = (sys_a.x as f64) - (sys_b.x as f64);
    let dy = ((sys_a.y as f64) - (sys_b.y as f64)) / 2.0;
    let dist = (dx * dx + dy * dy).sqrt();
    (dist * 4.0) as i32
}

pub fn generate_market(system: &PlanetarySystem, fluctuation: u8) -> (Vec<i32>, Vec<i32>) {
    let mut prices = Vec::with_capacity(COMMODITIES.len());
    let mut quantities = Vec::with_capacity(COMMODITIES.len());
    let econ = system.economy as i32;

    for item in &COMMODITIES {
        let vf = (fluctuation as i32) & item.mask;
        let mut changing = item.base_price + vf + (econ * item.gradient);
        changing &= 0xFF;
        let price = (changing * 4) / 10;

        let mut quant = (item.base_quant + vf - (econ * item.gradient)) & 0xFF;
        if quant > 127 {
            quant = 0;
        }
        quantities.push(quant & 0x3F);
        prices.push(price.max(1));
    }

    // Alien Items are never sold at stations
    if let Some(last) = quantities.last_mut() {
        *last = 0;
    }
    (prices, quantities)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_galaxy_1_lave_and_zaonce() {
        let gal = build_galaxy(1);
        assert_eq!(gal.len(), 256);
        assert_eq!(gal[7].name, "LAVE");
        assert_eq!(gal[7].x, 20);
        assert_eq!(gal[7].y, 173);
        assert_eq!(gal[129].name, "ZAONCE");
        assert_eq!(gal[147].name, "DISO");
    }
}
