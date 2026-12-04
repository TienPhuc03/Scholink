/**
 * Skills read from a CV's text (text layer or OCR) to prefill the Passport. Suggestions only:
 * the student reviews, edits or removes them before saving.
 *
 * Two sources, in this order: the items under a "Kỹ năng / Skills" heading (kept even when they
 * are not in the list below), then known skills mentioned anywhere. Matching ignores case and
 * Vietnamese accents, so OCR text that lost its accents still matches.
 */

/** Display name, then other spellings. `strict` ones (1–2 letters) only count inside the skills section. */
type CatalogEntry = { name: string; aliases?: string[]; strict?: boolean };

const CATALOG: readonly CatalogEntry[] = [
  // Programming languages
  { name: 'Python' },
  { name: 'Java' },
  { name: 'JavaScript', aliases: ['js', 'java script'] },
  { name: 'TypeScript', aliases: ['ts'], strict: true },
  { name: 'C', strict: true },
  { name: 'C++', aliases: ['cpp'] },
  { name: 'C#', aliases: ['c sharp', 'csharp'] },
  { name: 'Go', aliases: ['golang'], strict: true },
  { name: 'Rust' },
  { name: 'Kotlin' },
  { name: 'Swift' },
  { name: 'Dart' },
  { name: 'PHP' },
  { name: 'Ruby' },
  { name: 'R', strict: true },
  { name: 'MATLAB' },
  { name: 'SQL' },
  { name: 'HTML', aliases: ['html5'] },
  { name: 'CSS', aliases: ['css3'] },
  // Frameworks and platforms
  { name: 'React Native' },
  { name: 'React', aliases: ['reactjs', 'react.js'] },
  { name: 'Angular' },
  { name: 'Vue.js', aliases: ['vue', 'vuejs'] },
  { name: 'Next.js', aliases: ['nextjs'] },
  { name: 'Node.js', aliases: ['nodejs', 'node js'] },
  { name: 'NestJS', aliases: ['nest.js'] },
  { name: 'Express.js', aliases: ['expressjs'] },
  { name: 'Django' },
  { name: 'Flask' },
  { name: 'FastAPI' },
  { name: 'Spring Boot', aliases: ['spring'] },
  { name: '.NET', aliases: ['dotnet', 'asp.net'] },
  { name: 'Laravel' },
  { name: 'Flutter' },
  { name: 'Android' },
  { name: 'iOS' },
  { name: 'Tailwind CSS', aliases: ['tailwind', 'tailwindcss'] },
  { name: 'Bootstrap' },
  { name: 'REST API', aliases: ['restful', 'restful api', 'rest'] },
  { name: 'GraphQL' },
  { name: 'Unity' },
  // Data and AI
  { name: 'Machine Learning', aliases: ['hoc may'] },
  { name: 'Deep Learning', aliases: ['hoc sau'] },
  {
    name: 'Trí tuệ nhân tạo (AI)',
    aliases: ['tri tue nhan tao', 'artificial intelligence', 'ai'],
    strict: true,
  },
  {
    name: 'Xử lý ngôn ngữ tự nhiên (NLP)',
    aliases: ['nlp', 'natural language processing', 'xu ly ngon ngu tu nhien'],
  },
  { name: 'Computer Vision', aliases: ['thi giac may tinh'] },
  {
    name: 'Phân tích dữ liệu',
    aliases: ['data analysis', 'data analytics', 'phan tich du lieu'],
  },
  { name: 'Data Science', aliases: ['khoa hoc du lieu'] },
  { name: 'TensorFlow' },
  { name: 'PyTorch' },
  { name: 'Pandas' },
  { name: 'NumPy' },
  { name: 'scikit-learn', aliases: ['sklearn'] },
  { name: 'Power BI', aliases: ['powerbi'] },
  { name: 'Tableau' },
  { name: 'Excel', aliases: ['microsoft excel', 'ms excel'] },
  { name: 'Apache Spark', aliases: ['spark', 'pyspark'] },
  // Databases
  { name: 'MySQL' },
  { name: 'PostgreSQL', aliases: ['postgres'] },
  { name: 'MongoDB', aliases: ['mongo'] },
  { name: 'Redis' },
  { name: 'Firebase' },
  { name: 'SQL Server', aliases: ['mssql', 'ms sql'] },
  { name: 'Oracle' },
  // DevOps and tools
  { name: 'Git' },
  { name: 'GitHub' },
  { name: 'Docker' },
  { name: 'Kubernetes', aliases: ['k8s'] },
  { name: 'AWS', aliases: ['amazon web services'] },
  { name: 'Microsoft Azure', aliases: ['azure'] },
  { name: 'Google Cloud', aliases: ['gcp'] },
  { name: 'Linux', aliases: ['ubuntu'] },
  { name: 'CI/CD', aliases: ['ci cd'] },
  { name: 'Jira' },
  { name: 'Postman' },
  // Design and media
  { name: 'Figma' },
  { name: 'Photoshop', aliases: ['adobe photoshop'] },
  { name: 'Illustrator', aliases: ['adobe illustrator'] },
  { name: 'Canva' },
  {
    name: 'Thiết kế UI/UX',
    aliases: ['ui/ux', 'ui ux', 'ux/ui', 'ui design', 'ux design', 'thiet ke ui'],
  },
  { name: 'Premiere Pro', aliases: ['premiere', 'adobe premiere'] },
  { name: 'After Effects' },
  { name: 'CapCut' },
  { name: 'AutoCAD' },
  { name: 'SolidWorks' },
  { name: 'Blender' },
  // Office and business
  { name: 'Microsoft Office', aliases: ['ms office', 'tin hoc van phong'] },
  { name: 'Word', aliases: ['microsoft word', 'ms word'], strict: true },
  { name: 'PowerPoint', aliases: ['power point'] },
  { name: 'Marketing' },
  { name: 'Digital Marketing', aliases: ['marketing so'] },
  { name: 'SEO' },
  {
    name: 'Viết nội dung',
    aliases: ['content writing', 'copywriting', 'viet noi dung', 'content marketing'],
  },
  { name: 'Bán hàng', aliases: ['sales', 'ban hang'] },
  { name: 'Kế toán', aliases: ['accounting', 'ke toan'] },
  { name: 'Tài chính', aliases: ['finance', 'tai chinh'] },
  { name: 'Logistics' },
  { name: 'Quản lý dự án', aliases: ['project management', 'quan ly du an'] },
  { name: 'Agile' },
  { name: 'Scrum' },
  {
    name: 'Phân tích nghiệp vụ',
    aliases: ['business analysis', 'phan tich nghiep vu'],
  },
  { name: 'Nghiên cứu khoa học', aliases: ['research', 'nghien cuu khoa hoc'] },
  // Soft skills
  {
    name: 'Làm việc nhóm',
    aliases: ['teamwork', 'team work', 'lam viec nhom'],
  },
  {
    name: 'Giao tiếp',
    aliases: ['communication', 'giao tiep', 'ky nang giao tiep'],
  },
  { name: 'Thuyết trình', aliases: ['presentation', 'thuyet trinh'] },
  { name: 'Lãnh đạo', aliases: ['leadership', 'lanh dao'] },
  {
    name: 'Giải quyết vấn đề',
    aliases: ['problem solving', 'problem-solving', 'giai quyet van de'],
  },
  {
    name: 'Tư duy phản biện',
    aliases: ['critical thinking', 'tu duy phan bien'],
  },
  {
    name: 'Quản lý thời gian',
    aliases: ['time management', 'quan ly thoi gian'],
  },
  { name: 'Đàm phán', aliases: ['negotiation', 'dam phan'] },
  {
    name: 'Tư duy sáng tạo',
    aliases: ['creativity', 'creative thinking', 'tu duy sang tao'],
  },
  // Languages
  { name: 'Tiếng Anh', aliases: ['english', 'tieng anh'] },
  { name: 'Tiếng Nhật', aliases: ['japanese', 'tieng nhat'] },
  { name: 'Tiếng Trung', aliases: ['chinese', 'tieng trung', 'tieng hoa'] },
  { name: 'Tiếng Hàn', aliases: ['korean', 'tieng han'] },
  { name: 'Tiếng Pháp', aliases: ['french', 'tieng phap'] },
  { name: 'Tiếng Đức', aliases: ['german', 'tieng duc'] },
];

/** Lowercase, no accents (đ → d), punctuation other than + # . / to spaces, single spaces. */
export function normalizeForMatch(text: string): string {
  return text
    .toLowerCase()
    .normalize('NFD')
    .replace(/[̀-ͯ]/g, '')
    .replace(/đ/g, 'd')
    .replace(/[^a-z0-9+#./\n]+/g, ' ')
    .replace(/[ \t]+/g, ' ');
}

const escapeRe = (s: string) => s.replace(/[.*+?^${}()|[\]\\/]/g, '\\$&');

const COMPILED = CATALOG.map((e) => ({
  ...e,
  patterns: [e.name, ...(e.aliases ?? [])].map(
    (a) => new RegExp(`(^|[^a-z0-9+#])${escapeRe(normalizeForMatch(a).trim())}(?![a-z0-9+#])`, 'm'),
  ),
}));

// The heading is the whole line ("Kỹ năng", "SKILLS:", "Kỹ năng: Python, Java"), so a major such as
// "Công nghệ thông tin" or a sentence mentioning skills does not open the section.
const SECTION_START =
  /^\s*(ky nang|skills?|technical skills|soft skills|hard skills|ky nang chuyen mon|ky nang mem|tech stack|technologies|cong nghe su dung)\s*$/;
/** Headings of other sections that two-column layouts mix into the skills column. */
const HEADING_WORDS = /^(languages?|ngoai ngu|ky nang|skills?|lien he|contact|so thich|interests|profile|ho so)$/;
const SECTION_END =
  /^\s*(kinh nghiem|experience|work experience|hoc van|education|du an|projects?|chung chi|certificates?|certifications?|hoat dong|activities|so thich|interests|hobbies|thong tin|contact|lien he|muc tieu|objective|giai thuong|awards?|thanh tich|nguoi tham chieu|references?)\b/;

/** Items listed under a skills heading, in the CV's own words. */
function sectionItems(original: string): string[] {
  const lines = original.split(/\r?\n/);
  const items: string[] = [];
  let inSection = false;
  let taken = 0;
  for (const line of lines) {
    const norm = normalizeForMatch(line);
    // Only the part before ":" is compared, so "Kỹ năng: Python, Java" is a heading too.
    if (SECTION_START.test(normalizeForMatch(line.split(/[:：]/)[0]))) {
      inSection = true;
      taken = 0;
      // "Kỹ năng: Python, Java" keeps what follows the heading.
      const rest = line.replace(/^[^:：]*[:：]/, '');
      if (rest !== line) items.push(...splitItems(rest));
      continue;
    }
    if (!inSection) continue;
    if (SECTION_END.test(norm) || ++taken > 15) {
      inSection = false;
      continue;
    }
    items.push(...splitItems(line.replace(/^[^:：]{1,30}[:：]/, '')));
  }
  return items;
}

function splitItems(line: string): string[] {
  return line
    .split(/[,;•·|●▪◦•]|\s[-–]\s|\s{3,}/)
    .map((s) => s.replace(/^[\s\-–*+>]+|[\s.]+$/g, '').trim())
    .filter((s) => {
      if (catalogNameOf(s)) return true; // "C", "R" are real skills despite being one letter
      if (/@|https?:|www\./i.test(s) || HEADING_WORDS.test(normalizeForMatch(s).trim())) return false;
      if (s.length < 2 || s.length > 40 || s.split(/\s+/).length > 6) return false;
      // OCR noise ("ø TU 2 tt") is mostly symbols, digits and 1-letter words.
      const letters = (s.match(/\p{L}/gu) ?? []).length;
      const longWords = s.split(/\s+/).filter((w) => (w.match(/\p{L}/gu) ?? []).length >= 2).length;
      return letters / s.length >= 0.6 && longWords >= 1;
    });
}

/** Every spelling, normalized, to its display name: a section item is a known skill only if it is one. */
const BY_SPELLING = new Map<string, string>(
  CATALOG.flatMap((e) => [e.name, ...(e.aliases ?? [])].map((a) => [normalizeForMatch(a).trim(), e.name] as const)),
);

function catalogNameOf(item: string): string | undefined {
  return BY_SPELLING.get(normalizeForMatch(item).trim());
}

/** Skills found in [text], most specific first, without duplicates, at most [limit]. */
export function findSkillsInText(text: string, limit = 20): string[] {
  const found: string[] = [];
  const seen = new Set<string>();
  const add = (s: string) => {
    const key = normalizeForMatch(s).trim();
    if (key && !seen.has(key)) {
      seen.add(key);
      found.push(s);
    }
  };

  for (const item of sectionItems(text)) add(catalogNameOf(item) ?? item);

  const norm = normalizeForMatch(text);
  for (const e of COMPILED) {
    if (!e.strict && e.patterns.some((p) => p.test(norm))) add(e.name);
  }
  // "React Native" also matches "React": keep only the longer one when both came from the text.
  const result = found.filter(
    (s) => !found.some((o) => o !== s && normalizeForMatch(o).startsWith(`${normalizeForMatch(s).trim()} `)),
  );
  return result.slice(0, limit);
}
