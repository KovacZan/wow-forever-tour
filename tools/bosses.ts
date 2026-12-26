// What the game calls the bosses on the website's routes: creature ids and encounter ids.
// Checked against AllTheThings (Forever database, build 1.60.1.71619) and Deadly Boss Mods, December 2026.
//
// npc = creature ids, one of them is enough unless `all` is set.
// enc = encounter ids. Old dungeons have one from Classic and sometimes one that is new in Forever.
export interface Boss { npc?: number[]; enc?: number[]; all?: true }

const boss = (npc: number | number[], ...enc: number[]): Boss => ({ npc: [npc].flat(), ...(enc.length ? { enc } : {}) });
/** Nothing dies here: a pylon, a chest or a trap. */
const NOTHING: Boss = {};

export const BOSSES: Record<string, Record<string, Boss>> = {
  lbrs: {
    'highlord-omokk': boss(9196, 267),
    'shadow-hunter-voshgajin': boss(9236, 268),
    'war-master-voone': boss(9237, 269),
    'mother-smolderweb': boss(10596, 270),
    'urok-doomhowl': boss(10584, 271),
    'quartermaster-zigris': boss(9736, 272),
    'gizrul-the-slavener': boss(10268, 273),
    'halycon': boss(10220, 274),
    'overlord-wyrmthalak': boss(9568, 275),
  },
  ubrs: {
    'pyroguard-emberseer': boss(9816, 276, 3062),
    'warchief-rend-blackhand': boss(10429, 278, 3063),
    'the-beast': boss(10430, 279, 3068),
    'general-drakkisath': boss(10363, 280, 3069),
  },
  brd: {
    'baelgar': boss(9016, 235),
    'lord-incendius': boss(9017, 232),
    'fineous-darkvire': boss(9056, 234),
    'general-angerforge': boss(9033, 236),
    'golem-lord-argelmach': boss(8983, 237),
    'hurley-blackbreath': boss(9537, 238),
    'phalanx': boss(9502, 239),
    'ambassador-flamelash': boss(9156, 242),
    'the-seven': boss(9039, 243),
    'magmus': boss(9938, 244),
    'emperor-dagran-thaurissan': boss(9019, 245, 2790),
  },
  live: {
    'ezra-grimm': boss(11058),
    'postmaster-malown': boss(11143, 1885),
    'the-unforgiven': boss(10516, 472),
    'timmy-the-cruel': boss(10808, 474),
    'malor-the-zealous': boss(11032, 476),
    'cannon-master-willey': boss(10997, 475),
    'archivist-galford': boss(10811, 477),
    'balnazzar': boss([10813, 10812], 478),
  },
  ud: {
    'magistrate-barthilas': boss(10435, 482),
    'nerubenkan': boss(10437, 480),
    'baroness-anastari': boss(10436, 479),
    'maleki-the-pallid': boss(10438, 481),
    'ramstein-the-gorger': boss(10439, 483),
    'baron-rivendare': boss(10440, 484),
  },
  scholo: {
    'blood-steward-of-kirtonos': boss(14861),
    'kirtonos-the-herald': boss(10506, 451, 2805),
    'jandice-barov': boss(10503, 452, 2804),
    'rattlegore': boss(11622, 453, 2811),
    'marduk-blackpool': boss(10433, 454, 2809),
    'vectus': boss(10432, 455, 2813),
    'ras-frostwhisper': boss(10508, 456, 2810),
    'instructor-malicia': boss(10505, 457, 2803),
    'doctor-theolen-krastinov': boss(11261, 458, 2802),
    'lorekeeper-polkelt': boss(10901, 459, 2808),
    'the-ravenian': boss(10507, 460, 2812),
    'lord-alexei-barov': boss(10504, 461, 2807),
    'lady-illucia-barov': boss(10502, 462, 2806),
    'darkmaster-gandling': boss(1853, 463, 2801),
  },
  dme: {
    'pusillin': boss(14354),
    'zevrim-thornhoof': boss(11490, 343),
    'hydrospawn': boss(13280, 344),
    'lethtendris': boss(14327, 345),
    'alzzin-the-wildshaper': boss(11492, 346),
  },
  dmw: {
    'crystal-1': NOTHING,
    'crystal-2': NOTHING,
    'crystal-3': NOTHING,
    'illyanna-ravenoak': boss(11488, 347),
    'magister-kalendris': boss(11487, 348),
    'tendris-warpwood': boss(11489, 350),
    'crystals-4-5': NOTHING,
    'immolthar': boss(11496, 349),
    'prince-tortheldrin': boss(11486, 361),
  },
  dmn: {
    'fengus-chest': NOTHING,
    'guard-slipkik': NOTHING,
    'captain-kromcrush': NOTHING,
    'king-gordok': boss(11501, 368),
  },
  bmh: {
    'withermaw': boss(247195, 3315),
    'impaan': boss(247206, 3316),
    'bonesnout': boss(247198, 3322),
    'behemoth': boss(247207, 3323),
    'bloodmane': boss(247209, 3327),
    'varrox': boss(247234, 3334),
    'spirit': boss(247231, 3336),
  },
  sht: {
    'titanosaur': boss(253201, 3498),
    'raptors': boss(261811, 3499),
    'thunderhoof': boss(261812, 3500),
    'venomridge': boss(261813, 3501),
    'nanaya': boss(261809, 3502),
    'cinder': boss(261974, 3503),
    'bolt': boss(262081, 3505),
    'direhorn': boss(262127, 3507),
    'snowtalon': boss(262297, 3597),
    'vitrix': boss(272561, 3600),
  },
  st: {
    'atalalarion': boss(8580, 3582),
    'defenders': { npc: [5712, 5713, 5714, 5715, 5716, 5717], all: true },
    'jammalan': boss(5710, 488, 3589),
    'avatar-of-hakkar': boss(8443, 492, 3583),
    'dreamscythe': { npc: [5721, 5720], enc: [486, 3588, 487, 3587], all: true },
    'morphaz': { npc: [5719, 5722], enc: [490, 3586, 491, 3585], all: true },
    'shade-of-eranikus': boss(5709, 493, 3584),
  },
};

/** Instance ids, the eighth value of GetInstanceInfo(). */
export const INSTANCES: Record<string, number> = {
  lbrs: 229, ubrs: 229, brd: 230, live: 329, ud: 329, scholo: 289, dme: 429, dmw: 429, dmn: 429, bmh: 2974, sht: 3001, st: 109,
};

/** Zone maps the website names in its waypoints, from the UiMap table of the client. */
export const UI_MAPS: Record<string, number> = {
  'Western Plaguelands': 1422, 'Eastern Plaguelands': 1423, 'Searing Gorge': 1427, 'Swamp of Sorrows': 1435,
  'Feralas': 1444, 'Azshara': 1447, 'Un’Goro Crater': 1449,
};
