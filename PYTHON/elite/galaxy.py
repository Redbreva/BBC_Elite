"""
Authentic 1984 BBC Micro Elite Procedural Galaxy & Market Generator.

Implements Bell & Braben's 16-bit Tribonacci / Fibonacci PRNG (routines TT20,
TT24, TT25, QQ18, QQ23) using the exact 6-byte base seed (0x5A4A, 0x0248, 0xB753).
All 8 Galaxies x 256 Systems (2,048 worlds), planet names, economies,
governments, populations, productivities, species, "Goat Soup" descriptions,
and commodity prices match the 1984 BBC Model B Disc version.
"""

from __future__ import annotations
from dataclasses import dataclass
import math
from typing import List, Tuple

# Exact 6-byte base seed from BBC Micro Elite (w0, w1, w2)
BASE_SEED: Tuple[int, int, int] = (0x5A4A, 0x0248, 0xB753)

# Digram string from QQ18 for generating planet names
PAIRS = (
    "..LEXEGEZACEBISO"
    "USESARMAINDIREA."
    "ERATENBERALAVETI"
    "EDORQUANTEISRION"
)

# Full digram pair table used by Goat Soup extended text tokens
PAIRS0 = "ABOUSEITILETSTONLONUTHNO..LEXEGEZACEBISOUSESARMAINDIREA.ERATENBERALAVETIEDORQUANTEISRION"

GOV_NAMES = [
    "Anarchy",
    "Feudal",
    "Multi-Government",
    "Dictatorship",
    "Communist",
    "Confederacy",
    "Democracy",
    "Corporate State",
]

ECON_NAMES = [
    "Rich Industrial",
    "Average Industrial",
    "Poor Industrial",
    "Mainly Industrial",
    "Mainly Agricultural",
    "Rich Agricultural",
    "Average Agricultural",
    "Poor Agricultural",
]

UNIT_NAMES = ["t", "kg", "g"]


@dataclass(frozen=True)
class TradeGood:
    """Original BBC Elite trade commodity definition (QQ23)."""
    index: int
    name: str
    base_price: int      # Base price (in 0.1 Cr or raw internal table byte)
    gradient: int        # Signed price gradient with economy type
    base_quant: int      # Base quantity byte
    maskbyte: int        # Fluctuation bitmask
    units: int           # 0 = Tonnes (t), 1 = Kilograms (kg), 2 = Grams (g)

    @property
    def unit_str(self) -> str:
        return UNIT_NAMES[self.units]


# Exact 17 commodities from BBC Elite's QQ23 table
COMMODITIES: List[TradeGood] = [
    TradeGood(0,  "Food",          19,  -2,   6, 0x01, 0),
    TradeGood(1,  "Textiles",      20,  -1,  10, 0x03, 0),
    TradeGood(2,  "Radioactives",  65,  -3,   2, 0x07, 0),
    TradeGood(3,  "Slaves",        40,  -5, 226, 0x1F, 0),
    TradeGood(4,  "Liquor/Wines",  83,  -5, 251, 0x0F, 0),
    TradeGood(5,  "Luxuries",     196,   8,  54, 0x03, 0),
    TradeGood(6,  "Narcotics",    235,  29,   8, 0x78, 0),
    TradeGood(7,  "Computers",    154,  14,  56, 0x03, 0),
    TradeGood(8,  "Machinery",    117,   6,  40, 0x07, 0),
    TradeGood(9,  "Alloys",        78,   1,  17, 0x1F, 0),
    TradeGood(10, "Firearms",     124,  13,  29, 0x07, 0),
    TradeGood(11, "Furs",         176,  -9, 220, 0x3F, 0),
    TradeGood(12, "Minerals",      32,  -1,  53, 0x03, 0),
    TradeGood(13, "Gold",          97,  -1,  66, 0x07, 1),
    TradeGood(14, "Platinum",     171,  -2,  55, 0x1F, 1),
    TradeGood(15, "Gem-Stones",    45,  -1, 250, 0x0F, 2),
    TradeGood(16, "Alien Items",   53,  15, 192, 0x07, 0),
]


# Goat Soup description grammar table (TT25 /ians-text-elite)
DESC_LIST = [
    # 81 (0x81)
    ["fabled", "notable", "well known", "famous", "noted"],
    # 82
    ["very", "mildly", "most", "reasonably", ""],
    # 83
    ["ancient", "\x95", "great", "vast", "pink"],
    # 84
    ["\x9E \x9D plantations", "mountains", "\x9C", "\x94 forests", "oceans"],
    # 85
    ["shyness", "silliness", "mating traditions", "loathing of \x86", "love for \x86"],
    # 86
    ["food blenders", "tourists", "poetry", "discos", "\x8E"],
    # 87
    ["talking tree", "crab", "bat", "lobst", "\xB2"],
    # 88
    ["beset", "plagued", "ravaged", "cursed", "scourged"],
    # 89
    ["\x96 civil war", "\x9B \x98 \x99s", "a \x9B disease", "\x96 earthquakes", "\x96 solar activity"],
    # 8A
    ["its \x83 \x84", "the \xB1 \x98 \x99", "its inhabitants' \x9A \x85", "\xA1", "its \x8D \x8E"],
    # 8B
    ["juice", "brandy", "water", "brew", "gargle blasters"],
    # 8C
    ["\xB2", "\x98 \x99", "\x98 \xB2", "\x98 \x9B", "\x9B \xB2"],
    # 8D
    ["fabulous", "exotic", "hoopy", "unusual", "exciting"],
    # 8E
    ["cuisine", "night life", "casinos", "sit coms", " \xA1 "],
    # 8F
    ["\xB0", "The planet \xB0", "The world \xB0", "This planet", "This world"],
    # 90
    ["n unremarkable", " boring", " dull", " tedious", " revolting"],
    # 91
    ["planet", "world", "place", "little planet", "dump"],
    # 92
    ["wasp", "moth", "grub", "ant", "\xB2"],
    # 93
    ["poet", "arts graduate", "yak", "snail", "slug"],
    # 94
    ["tropical", "dense", "rain", "impenetrable", "exuberant"],
    # 95
    ["funny", "weird", "unusual", "strange", "peculiar"],
    # 96
    ["frequent", "occasional", "unpredictable", "dreadful", "deadly"],
    # 97
    ["\x82 \x81 for \x8A", "\x82 \x81 for \x8A and \x8A", "\x88 by \x89", "\x82 \x81 for \x8A but \x88 by \x89", "a\x90 \x91"],
    # 98
    ["\x9B", "mountain", "edible", "tree", "spotted"],
    # 99
    ["\x9F", "\xA0", "\x87oid", "\x93", "\x92"],
    # 9A
    ["ancient", "exceptional", "eccentric", "ingrained", "\x95"],
    # 9B
    ["killer", "deadly", "evil", "lethal", "vicious"],
    # 9C
    ["parking meters", "dust clouds", "ice bergs", "rock formations", "volcanoes"],
    # 9D
    ["plant", "tulip", "banana", "corn", "\xB2weed"],
    # 9E
    ["\xB2", "\xB1 \xB2", "\xB1 \x9B", "inhabitant", "\xB1 \xB2"],
    # 9F
    ["shrew", "beast", "bison", "snake", "wolf"],
    # A0
    ["leopard", "cat", "monkey", "goat", "fish"],
    # A1
    ["\x8C \x8B", "\xB1 \x9F \xA2", "its \x8D \xA0 \xA2", "\xA3 \xA4", "\x8C \x8B"],
    # A2
    ["meat", "cutlet", "steak", "burgers", "soup"],
    # A3
    ["ice", "mud", "Zero-G", "vacuum", "\xB1 ultra"],
    # A4
    ["hockey", "cricket", "karate", "polo", "tennis"],
]


def tweak_seed(w0: int, w1: int, w2: int) -> Tuple[int, int, int]:
    """Advance the 16-bit Tribonacci seed by one step (TT20)."""
    temp = (w0 + w1 + w2) & 0xFFFF
    return w1, w2, temp


def _twist_byte(x: int) -> int:
    """Rotate a single byte left by 1 bit (carrying bit 7 into bit 0)."""
    return ((2 * (x & 0x7F)) + (x >> 7)) & 0xFF


def _twist_word(w: int) -> int:
    """Rotate both high and low bytes of a 16-bit word (Galactic Hyperdrive step)."""
    hi = _twist_byte((w >> 8) & 0xFF)
    lo = _twist_byte(w & 0xFF)
    return (hi << 8) | lo


def get_galaxy_seed(galaxy_num: int) -> Tuple[int, int, int]:
    """Return the starting seed (w0, w1, w2) for galaxy_num (1..8)."""
    w0, w1, w2 = BASE_SEED
    steps = (galaxy_num - 1) & 0x07
    for _ in range(steps):
        w0 = _twist_word(w0)
        w1 = _twist_word(w1)
        w2 = _twist_word(w2)
    return w0, w1, w2


@dataclass
class PlanetarySystem:
    """Complete procedural system record matching BBC Micro Elite."""
    index: int
    galaxy_num: int
    name: str
    x: int
    y: int
    economy: int
    govtype: int
    techlevel: int       # Internal techlevel (displayed as techlevel + 1)
    population: int      # In 0.1 Billions
    productivity: int    # In M Cr
    radius: int          # In km
    goatsoup_seed: Tuple[int, int, int, int]
    species: str
    description: str

    @property
    def economy_name(self) -> str:
        return ECON_NAMES[self.economy]

    @property
    def government_name(self) -> str:
        return GOV_NAMES[self.govtype]

    @property
    def display_tech_level(self) -> int:
        return self.techlevel + 1


def _generate_species(w0: int, w1: int, w2: int) -> str:
    """Compute the inhabitants description string using the original bit rules."""
    w2_hi = (w2 >> 8) & 0xFF
    w2_lo = w2 & 0xFF
    w0_hi = (w0 >> 8) & 0xFF
    w1_hi = (w1 >> 8) & 0xFF

    if (w2_lo & 0x80) == 0:
        return "Human Colonials"

    adj1_idx = (w2_hi >> 2) & 0x07
    adj2_idx = (w2_hi >> 5) & 0x07
    adj3_idx = (w0_hi ^ w1_hi) & 0x07
    type_idx = (w2_hi & 0x03) + adj3_idx & 0x07

    adj1_table = ["Large", "Fierce", "Small", "", "", "", "", ""]
    adj2_table = ["Green", "Red", "Yellow", "Blue", "Black", "Harmless", "", ""]
    adj3_table = ["Slimy", "Bug-Eyed", "Horned", "Bony", "Fat", "Furry", "", ""]
    species_table = ["Rodents", "Frogs", "Lizards", "Lobsters", "Birds", "Humanoids", "Felines", "Insects"]

    parts = [
        adj1_table[adj1_idx],
        adj2_table[adj2_idx],
        adj3_table[adj3_idx],
        species_table[type_idx],
    ]
    return " ".join(p for p in parts if p)


def _gen_rnd_number(seed: List[int]) -> int:
    """Exact 6502 TT25 pseudo-random step for Goat Soup (gen_rnd_number)."""
    x = (seed[0] * 2) & 0xFF
    a = x + seed[2] + (1 if seed[0] > 127 else 0)
    seed[0] = a & 0xFF
    seed[2] = x

    carry = a >> 8
    x = seed[1]
    a = (carry + x + seed[3]) & 0xFF
    seed[1] = a
    seed[3] = x
    return a


def _generate_goat_soup(source: str, planet_name: str, seed: List[int]) -> str:
    """Recursively expand BBC Elite Goat Soup tokens (TT25)."""
    out: List[str] = []
    for ch in source:
        c = ord(ch)
        if c < 0x80:
            out.append(ch)
        elif c <= 0xA4:
            rnd = _gen_rnd_number(seed)
            choice = (
                (1 if rnd >= 0x33 else 0)
                + (1 if rnd >= 0x66 else 0)
                + (1 if rnd >= 0x99 else 0)
                + (1 if rnd >= 0xCC else 0)
            )
            sub = DESC_LIST[c - 0x81][choice]
            out.append(_generate_goat_soup(sub, planet_name, seed))
        elif c == 0xB0:
            out.append(planet_name.capitalize())
        elif c == 0xB1:
            base = planet_name.capitalize()
            if base and base[-1].lower() in ("e", "i"):
                base = base[:-1]
            out.append(base + "ian")
        elif c == 0xB2:
            length = _gen_rnd_number(seed) & 3
            rname = []
            for _ in range(length + 1):
                x = _gen_rnd_number(seed) & 0x3E
                if PAIRS0[x] != ".":
                    rname.append(PAIRS0[x])
                if PAIRS0[x + 1] != ".":
                    rname.append(PAIRS0[x + 1])
            word = "".join(rname).capitalize()
            out.append(word)
    return "".join(out)


def build_galaxy(galaxy_num: int = 1) -> List[PlanetarySystem]:
    """Generate all 256 systems for the requested galaxy (1..8)."""
    w0, w1, w2 = get_galaxy_seed(galaxy_num)
    systems: List[PlanetarySystem] = []

    for idx in range(256):
        x = (w1 >> 8) & 0xFF
        y = (w0 >> 8) & 0xFF

        govtype = (w1 >> 3) & 0x07
        economy = (w0 >> 8) & 0x07
        if govtype <= 1:
            economy = economy | 2

        techlevel = ((w1 >> 8) & 0x03) + (economy ^ 7)
        techlevel += govtype >> 1
        if (govtype & 1) == 1:
            techlevel += 1

        population = 4 * techlevel + economy + govtype + 1
        productivity = ((economy ^ 7) + 3) * (govtype + 4) * population * 8
        radius = 256 * (((w2 >> 8) & 0x0F) + 11) + x

        goatsoup_seed = (
            w1 & 0xFF,
            (w1 >> 8) & 0xFF,
            w2 & 0xFF,
            (w2 >> 8) & 0xFF,
        )

        species = _generate_species(w0, w1, w2)

        # Planet name uses 4 tweaks of the seed
        longname = (w0 & 0x40) != 0
        pair1 = 2 * ((w2 >> 8) & 0x1F)
        w0, w1, w2 = tweak_seed(w0, w1, w2)
        pair2 = 2 * ((w2 >> 8) & 0x1F)
        w0, w1, w2 = tweak_seed(w0, w1, w2)
        pair3 = 2 * ((w2 >> 8) & 0x1F)
        w0, w1, w2 = tweak_seed(w0, w1, w2)
        pair4 = 2 * ((w2 >> 8) & 0x1F)
        w0, w1, w2 = tweak_seed(w0, w1, w2)

        raw_chars = [
            PAIRS[pair1], PAIRS[pair1 + 1],
            PAIRS[pair2], PAIRS[pair2 + 1],
            PAIRS[pair3], PAIRS[pair3 + 1],
        ]
        if longname:
            raw_chars.extend([PAIRS[pair4], PAIRS[pair4 + 1]])
        name = "".join(ch for ch in raw_chars if ch != ".")

        # Generate Goat Soup planet description
        soup_seed_mut = list(goatsoup_seed)
        raw_desc = _generate_goat_soup("\x8F is \x97.", name, soup_seed_mut)
        # Clean up double spaces
        desc = " ".join(raw_desc.split())
        if desc:
            desc = desc[0].upper() + desc[1:]

        systems.append(
            PlanetarySystem(
                index=idx,
                galaxy_num=galaxy_num,
                name=name,
                x=x,
                y=y,
                economy=economy,
                govtype=govtype,
                techlevel=techlevel,
                population=population,
                productivity=productivity,
                radius=radius,
                goatsoup_seed=goatsoup_seed,
                species=species,
                description=desc,
            )
        )

    return systems


def distance_between(sys_a: PlanetarySystem, sys_b: PlanetarySystem) -> int:
    """
    Calculate distance between two systems in 0.1 Light Years (matching BBC Elite).
    Formula: 4 * int(sqrt(dx^2 + (dy // 2)^2))
    """
    dx = sys_a.x - sys_b.x
    dy = (sys_a.y - sys_b.y) // 2
    dist = int(math.isqrt(dx * dx + dy * dy)) * 4
    return dist


def generate_market(system: PlanetarySystem, fluct: int = 0) -> Tuple[List[int], List[int]]:
    """
    Compute market prices (in 0.1 Cr) and quantities for a system and random
    fluctuation byte (matching QQ23 / genmarket in BBC Micro Elite).
    """
    prices: List[int] = []
    quantities: List[int] = []

    for item in COMMODITIES:
        product = system.economy * item.gradient
        changing = fluct & item.maskbyte
        q = (item.base_quant + changing - product) & 0xFF
        if q & 0x80:
            q = 0  # Clip negative to 0
        quantity = q & 0x3F

        q_price = (item.base_price + changing + product) & 0xFF
        price = (q_price * 4)  # In 0.1 Cr

        # Alien Items are never available to buy on the market
        if item.name == "Alien Items":
            quantity = 0

        prices.append(price)
        quantities.append(quantity)

    return prices, quantities
