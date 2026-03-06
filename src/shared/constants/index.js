// VibeKedah Constants
// Extracted from App.jsx for better maintainability

export const OWNER_EMAIL = (import.meta.env.VITE_OWNER_EMAIL || 'zarulijam@gmail.com').trim().toLowerCase();
export const ADMIN_EMAILS = (import.meta.env.VITE_ADMIN_EMAILS || 'zarulijam@gmail.com')
    .split(',')
    .map((email) => email.trim().toLowerCase())
    .filter(Boolean);

export const DISTRICT_INFO = {
    langkawi: { name: 'Langkawi' },
    jerlun: { name: 'Jerlun' },
    kubang_pasu: { name: 'Kubang Pasu' },
    padang_terap: { name: 'Padang Terap' },
    pokok_sena: { name: 'Pokok Sena' },
    alor_setar: { name: 'Alor Setar' },
    kuala_kedah: { name: 'Kuala Kedah' },
    pendang: { name: 'Pendang' },
    jerai: { name: 'Jerai' },
    merbok: { name: 'Merbok' },
    sik: { name: 'Sik' },
    baling: { name: 'Baling' },
    sungai_petani: { name: 'Sungai Petani' },
    padang_serai: { name: 'Padang Serai' },
    kulim: { name: 'Kulim' }
};

export const DISTRICT_OPTIONS = Array.from(
    new Set(Object.values(DISTRICT_INFO).map((entry) => entry.name))
).sort();

// SVG map path mappings for Kedah Constituencies
export const ANCHOR_PATH_TO_DISTRICT = {
    'langkawi_1': 'langkawi',
    'langkawi_2': 'langkawi',
    'langkawi_3': 'langkawi',
    'jerlun': 'jerlun',
    'kubang_pasu': 'kubang_pasu',
    'padang_terap': 'padang_terap',
    'pokok_sena': 'pokok_sena',
    'alor_setar': 'alor_setar',
    'kuala_kedah': 'kuala_kedah',
    'pendang': 'pendang',
    'jerai': 'jerai',
    'merbok': 'merbok',
    'sik': 'sik',
    'baling': 'baling',
    'sungai_petani': 'sungai_petani',
    'padang_serai': 'padang_serai',
    'kulim': 'kulim'
};

export const MANUAL_REGION_DISTRICT = {
    ...ANCHOR_PATH_TO_DISTRICT
};

export const BUNDLED_HOVER_DISTRICTS = new Set(['alor_setar', 'pokok_sena']);
export const DEFAULT_MAP_FILL = '#22c55e'; // Kedah Green
export const TERMINAL_CONTEXT = 'malaysia:~/Kedah';
export const DEPLOY_COMMAND = '$ vibe deploy --target live';

export const HEADER_LINKS = [
    { label: 'Map', sectionId: 'map' },
    { label: 'Forum', page: 'forum' },

    { label: 'Showcase', page: 'showcase' },
    { label: 'Hall of Fame', page: 'hall-of-fame' },
    { label: 'Leaderboard', page: 'leaderboard' },
    { label: 'How it works', page: 'how-it-works' },
    { label: 'Coming Soon', page: 'coming-soon' }
];

export const SPRINT_MODULE_STEPS = [
    'Day 1: Concept & Problem Identification',
    'Day 2: Target User Profile',
    'Day 3: One-Liner Value Proposition',
    'Day 4: Core Feature Blueprint',
    'Day 5: Visual Interface & Vibe',
    'Day 6: Final Description & Polish',
    'Day 7: [Live] Show & Final Review'
];

export const KDH_SHOWCASE_CACHE_KEY = 'kdh_showcase_cache_v1';

// Game constants
export const GAME_ITEMS = [
    { id: 'desk_basic', name: 'Basic Desk', cost: 0, buildRate: 1, level: 1, emoji: '🪑' },
    { id: 'laptop', name: 'Laptop', cost: 100, buildRate: 3, level: 1, emoji: '💻' },
    { id: 'coffee', name: 'Coffee Mug', cost: 50, buildRate: 1, level: 1, emoji: '☕' },
    { id: 'plant', name: 'Office Plant', cost: 80, buildRate: 1, level: 2, emoji: '🌱' },
    { id: 'bookshelf', name: 'Tech Bookshelf', cost: 200, buildRate: 5, level: 2, emoji: '📚' },
    { id: 'kedah_flag', name: 'Kedah Flag', cost: 250, buildRate: 5, level: 2, emoji: '🏴' },
    { id: 'whiteboard', name: 'Whiteboard', cost: 300, buildRate: 7, level: 3, emoji: '📋' },
    { id: 'monitor_dual', name: 'Dual Monitors', cost: 500, buildRate: 10, level: 3, emoji: '🖥️' },
    { id: 'standing_desk', name: 'Standing Desk', cost: 400, buildRate: 8, level: 4, emoji: '🏋️' },
    { id: 'trophy', name: 'Sprint Trophy', cost: 1000, buildRate: 15, level: 5, emoji: '🏆' },
    { id: 'rocket', name: 'Rocket Model', cost: 800, buildRate: 12, level: 5, emoji: '🚀' },
    { id: 'server_rack', name: 'Server Rack', cost: 1500, buildRate: 20, level: 7, emoji: '🖧' },
];

export const GAME_LEVELS = [
    { level: 1, xpRequired: 0, label: 'Newbie Builder' },
    { level: 2, xpRequired: 100, label: 'Junior Builder' },
    { level: 3, xpRequired: 300, label: 'Builder' },
    { level: 4, xpRequired: 600, label: 'Senior Builder' },
    { level: 5, xpRequired: 1000, label: 'Expert Builder' },
    { level: 6, xpRequired: 1500, label: 'Master Builder' },
    { level: 7, xpRequired: 2500, label: 'Legendary Builder' },
];

export const GAME_VIBE_REWARDS = {
    class_attendance: 50,
    sprint_submission: 100,
    forum_post: 20,
    forum_reply: 10,
    bug_squash: 5,
};

export const GAME_XP_REWARDS = {
    class_attendance: 25,
    sprint_submission: 50,
    forum_post: 5,
    item_purchase: 10,
};
