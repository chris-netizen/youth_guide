/**
 * Scripture reference parsing and sanity-checking.
 *
 * This exists because the 2027 source document contains `MEMORY VERSE: DAN.
 * 34:9` against a quotation from Deuteronomy 34:9 — and Daniel has twelve
 * chapters. A reference that names a chapter the book does not have is a typo
 * that no amount of proofreading the prose would catch, so the importer checks
 * it mechanically.
 *
 * Verse numbers are deliberately not validated: that needs the verse counts for
 * all 1,189 chapters, and the reader app already has the Bible in SQLite. A
 * wrong chapter is the error that actually occurs.
 */

interface Book {
  name: string;
  chapters: number;
  /** Normalised spellings that resolve to this book. */
  aliases: string[];
}

const BOOKS: Book[] = [
  { name: 'Genesis', chapters: 50, aliases: ['GEN', 'GE', 'GN'] },
  { name: 'Exodus', chapters: 40, aliases: ['EXO', 'EX', 'EXOD'] },
  { name: 'Leviticus', chapters: 27, aliases: ['LEV', 'LE', 'LV'] },
  { name: 'Numbers', chapters: 36, aliases: ['NUM', 'NU', 'NM', 'NB'] },
  { name: 'Deuteronomy', chapters: 34, aliases: ['DEUT', 'DEU', 'DT'] },
  { name: 'Joshua', chapters: 24, aliases: ['JOSH', 'JOS', 'JSH'] },
  { name: 'Judges', chapters: 21, aliases: ['JUDG', 'JDG', 'JG'] },
  { name: 'Ruth', chapters: 4, aliases: ['RUTH', 'RU', 'RTH'] },
  { name: '1 Samuel', chapters: 31, aliases: ['1SAM', '1SA', '1S', 'ISAM'] },
  { name: '2 Samuel', chapters: 24, aliases: ['2SAM', '2SA', '2S', 'IISAM'] },
  { name: '1 Kings', chapters: 22, aliases: ['1KINGS', '1KGS', '1KI', '1K'] },
  { name: '2 Kings', chapters: 25, aliases: ['2KINGS', '2KGS', '2KI', '2K'] },
  { name: '1 Chronicles', chapters: 29, aliases: ['1CHRONICLES', '1CHR', '1CH'] },
  { name: '2 Chronicles', chapters: 36, aliases: ['2CHRONICLES', '2CHR', '2CH'] },
  { name: 'Ezra', chapters: 10, aliases: ['EZRA', 'EZR'] },
  { name: 'Nehemiah', chapters: 13, aliases: ['NEH', 'NE'] },
  { name: 'Esther', chapters: 10, aliases: ['ESTH', 'EST', 'ES'] },
  { name: 'Job', chapters: 42, aliases: ['JOB', 'JB'] },
  { name: 'Psalms', chapters: 150, aliases: ['PSALM', 'PSALMS', 'PSA', 'PS', 'PSS'] },
  { name: 'Proverbs', chapters: 31, aliases: ['PROV', 'PRO', 'PRV', 'PR'] },
  { name: 'Ecclesiastes', chapters: 12, aliases: ['ECCL', 'ECCLES', 'ECC', 'EC', 'QOH'] },
  {
    name: 'Song of Solomon',
    chapters: 8,
    aliases: ['SONGOFSOLOMON', 'SONGOFSONGS', 'SONG', 'SOS', 'CANT'],
  },
  { name: 'Isaiah', chapters: 66, aliases: ['ISA', 'IS'] },
  { name: 'Jeremiah', chapters: 52, aliases: ['JER', 'JR'] },
  { name: 'Lamentations', chapters: 5, aliases: ['LAM', 'LA'] },
  { name: 'Ezekiel', chapters: 48, aliases: ['EZEK', 'EZE', 'EZK'] },
  { name: 'Daniel', chapters: 12, aliases: ['DAN', 'DA', 'DN'] },
  { name: 'Hosea', chapters: 14, aliases: ['HOS', 'HO'] },
  { name: 'Joel', chapters: 3, aliases: ['JOEL', 'JOE', 'JL'] },
  { name: 'Amos', chapters: 9, aliases: ['AMOS', 'AM'] },
  { name: 'Obadiah', chapters: 1, aliases: ['OBAD', 'OBA', 'OB'] },
  { name: 'Jonah', chapters: 4, aliases: ['JONAH', 'JON', 'JNH'] },
  { name: 'Micah', chapters: 7, aliases: ['MIC', 'MC'] },
  { name: 'Nahum', chapters: 3, aliases: ['NAH', 'NA'] },
  { name: 'Habakkuk', chapters: 3, aliases: ['HAB', 'HB'] },
  { name: 'Zephaniah', chapters: 3, aliases: ['ZEPH', 'ZEP', 'ZP'] },
  { name: 'Haggai', chapters: 2, aliases: ['HAG', 'HG'] },
  { name: 'Zechariah', chapters: 14, aliases: ['ZECH', 'ZEC', 'ZC'] },
  { name: 'Malachi', chapters: 4, aliases: ['MAL', 'ML'] },

  { name: 'Matthew', chapters: 28, aliases: ['MATT', 'MAT', 'MT'] },
  { name: 'Mark', chapters: 16, aliases: ['MARK', 'MRK', 'MK', 'MR'] },
  { name: 'Luke', chapters: 24, aliases: ['LUKE', 'LUK', 'LK'] },
  { name: 'John', chapters: 21, aliases: ['JOHN', 'JHN', 'JN'] },
  { name: 'Acts', chapters: 28, aliases: ['ACTS', 'ACT', 'AC'] },
  { name: 'Romans', chapters: 16, aliases: ['ROM', 'RO', 'RM'] },
  { name: '1 Corinthians', chapters: 16, aliases: ['1CORINTHIANS', '1COR', '1CO', 'ICOR'] },
  { name: '2 Corinthians', chapters: 13, aliases: ['2CORINTHIANS', '2COR', '2CO', 'IICOR'] },
  { name: 'Galatians', chapters: 6, aliases: ['GAL', 'GA'] },
  { name: 'Ephesians', chapters: 6, aliases: ['EPH', 'EPHES'] },
  { name: 'Philippians', chapters: 4, aliases: ['PHIL', 'PHP', 'PHILIP'] },
  { name: 'Colossians', chapters: 4, aliases: ['COL', 'CO'] },
  {
    name: '1 Thessalonians',
    chapters: 5,
    aliases: ['1THESSALONIANS', '1THESS', '1THES', '1TH'],
  },
  {
    name: '2 Thessalonians',
    chapters: 3,
    aliases: ['2THESSALONIANS', '2THESS', '2THES', '2TH'],
  },
  { name: '1 Timothy', chapters: 6, aliases: ['1TIMOTHY', '1TIM', '1TI', 'ITIM'] },
  { name: '2 Timothy', chapters: 4, aliases: ['2TIMOTHY', '2TIM', '2TI', 'IITIM'] },
  { name: 'Titus', chapters: 3, aliases: ['TITUS', 'TIT', 'TI'] },
  // PHIL is Philippians by convention; Philemon needs PHLM or PHM.
  { name: 'Philemon', chapters: 1, aliases: ['PHILEMON', 'PHLM', 'PHM', 'PHILEM'] },
  { name: 'Hebrews', chapters: 13, aliases: ['HEB', 'HE'] },
  { name: 'James', chapters: 5, aliases: ['JAMES', 'JAS', 'JM'] },
  { name: '1 Peter', chapters: 5, aliases: ['1PETER', '1PET', '1PE', '1P', 'IPET'] },
  { name: '2 Peter', chapters: 3, aliases: ['2PETER', '2PET', '2PE', '2P', 'IIPET'] },
  { name: '1 John', chapters: 5, aliases: ['1JOHN', '1JHN', '1JN', '1J', 'IJOHN'] },
  { name: '2 John', chapters: 1, aliases: ['2JOHN', '2JHN', '2JN', '2J', 'IIJOHN'] },
  { name: '3 John', chapters: 1, aliases: ['3JOHN', '3JHN', '3JN', '3J', 'IIIJOHN'] },
  { name: 'Jude', chapters: 1, aliases: ['JUDE', 'JUD', 'JD'] },
  { name: 'Revelation', chapters: 22, aliases: ['REVELATION', 'REV', 'RE', 'RV'] },
];

const BY_ALIAS = new Map<string, Book>();

const ROMAN: Record<string, string> = { '1': 'I', '2': 'II', '3': 'III' };

/**
 * Registers a spelling, and its Roman-numeral twin where one exists.
 *
 * The editions write both `1 KINGS` and `I KINGS`. Generating the Roman form
 * from each Arabic one covers every numbered book and every abbreviation of it
 * at once — and does it without letting the parser treat a leading `I` as a
 * numeral, which is what made ISAIAH resolve to 1 Samuel.
 */
function register(spelling: string, book: Book): void {
  const key = normalise(spelling);
  BY_ALIAS.set(key, book);

  const lead = key[0];
  const roman = lead ? ROMAN[lead] : undefined;
  if (roman) BY_ALIAS.set(roman + key.slice(1), book);
}

for (const book of BOOKS) {
  register(book.name, book);
  for (const alias of book.aliases) register(alias, book);
}

/**
 * Spellings the editions actually use.
 *
 * Every one of these was reported as "not a book of the Bible" on a real
 * import. They are mistakes in the document, but unambiguous ones — and
 * refusing them buried the handful of references that are genuinely wrong under
 * two dozen that are merely misspelled, which is the surest way to get a
 * reviewer to stop reading the list.
 */
const MISSPELLINGS: Record<string, string> = {
  HEBREW: 'Hebrews',
  COLOSSIAN: 'Colossians',
  MATHEW: 'Matthew',
  MATTHEWS: 'Matthew',
  PHILIPIANS: 'Philippians',
  PHILIPIAN: 'Philippians',
  PHILIPPIAN: 'Philippians',
  PROVERB: 'Proverbs',
  '1CORINTH': '1 Corinthians',
  '2CORINTH': '2 Corinthians',
  '1CORINTHIAN': '1 Corinthians',
  '2CORINTHIAN': '2 Corinthians',
  ROMAN: 'Romans',
  GALATIAN: 'Galatians',
  EPHESIAN: 'Ephesians',
  REVELATIONS: 'Revelation',
  NUMBER: 'Numbers',
  JUDGE: 'Judges',
  LAMENTATION: 'Lamentations',
  ECCLESIASTE: 'Ecclesiastes',
  '1THESSALONIAN': '1 Thessalonians',
  '2THESSALONIAN': '2 Thessalonians',
  JAME: 'James',
  PSALMS: 'Psalms',
};

const BY_NAME = new Map(BOOKS.map((book) => [book.name, book]));
for (const [spelling, name] of Object.entries(MISSPELLINGS)) {
  const book = BY_NAME.get(name);
  if (book) register(spelling, book);
}

/** Upper-case, drop everything that is not a letter or digit. */
function normalise(text: string): string {
  return text.toUpperCase().replace(/[^A-Z0-9]/g, '');
}

export interface ScriptureReference {
  /** The book as the canon spells it, e.g. '1 Corinthians'. */
  book: string;
  chapter: number;
  verseStart: number;
  verseEnd: number | null;
  /** The text this was parsed out of, trimmed. */
  raw: string;
}

const REFERENCE = new RegExp(
  // Arabic numerals only. Accepting I/II/III here ate the first letter of any
  // book beginning with one: ISAIAH parsed as "1 SAIAH" and failed, and ISA
  // parsed as "1 SA" — 1 Samuel — which RESOLVED, silently pointing a reader at
  // the wrong book entirely. Roman forms are handled by the alias table below,
  // where IITIM and IJOHN are matched whole and cannot swallow a letter.
  '([1-3])?\\s*' +
    '([A-Za-z][A-Za-z.\\s]*?)' + // book name, lazily so the chapter wins the digits
    '\\.?\\s*' +
    '(\\d{1,3})' + // chapter
    '\\s*[:.]\\s*' + // chapter/verse separator; some entries use a full stop
    '(\\d{1,3})' + // first verse
    '(?:\\s*[-–—]\\s*(\\d{1,3}))?', // optional range end
);

/**
 * Pulls the first reference out of a piece of text, or null when there isn't
 * one. Returning null rather than guessing matters: a guessed reference would
 * send a reader to the wrong passage, which is worse than showing none.
 */
export function parseReference(text: string): ScriptureReference | null {
  if (!text) return null;
  const match = REFERENCE.exec(text);
  if (!match) return null;

  const [, numeral, rawBook, chapter, verseStart, verseEnd] = match;
  if (!rawBook || !chapter || !verseStart) return null;

  const book = BY_ALIAS.get(normalise((numeral ?? '') + rawBook));
  if (!book) return null;

  return {
    book: book.name,
    chapter: Number(chapter),
    verseStart: Number(verseStart),
    verseEnd: verseEnd ? Number(verseEnd) : null,
    raw: match[0].trim(),
  };
}

export interface ReferenceProblem {
  kind: 'unknown_book' | 'chapter_out_of_range' | 'backwards_range' | 'unparseable';
  detail: string;
}

/**
 * Checks a reference as written. An empty result means nothing is demonstrably
 * wrong — not that the citation is correct, which only a human can say.
 */
export function checkReference(text: string): ReferenceProblem | null {
  const trimmed = (text ?? '').trim();
  if (!trimmed) return null;

  const reference = parseReference(trimmed);
  if (!reference) {
    // Only complain when it looks like someone meant to write a reference.
    if (/\d\s*[:.]\s*\d/.test(trimmed)) {
      const bookish = /^([1-3]|I{1,3})?\s*([A-Za-z][A-Za-z.\s]*?)\s*\d/.exec(trimmed);
      if (bookish?.[2]) {
        return {
          kind: 'unknown_book',
          detail: `"${bookish[2].trim()}" is not a book of the Bible.`,
        };
      }
      return { kind: 'unparseable', detail: `Could not read a reference from "${trimmed}".` };
    }
    return null;
  }

  const book = BY_ALIAS.get(normalise(reference.book));
  if (!book) return { kind: 'unknown_book', detail: `"${reference.book}" is not a known book.` };

  if (reference.chapter > book.chapters) {
    return {
      kind: 'chapter_out_of_range',
      detail: `${book.name} has ${book.chapters} chapter${book.chapters === 1 ? '' : 's'}, so ${
        book.name
      } ${reference.chapter} does not exist.`,
    };
  }

  if (reference.verseEnd !== null && reference.verseEnd < reference.verseStart) {
    return {
      kind: 'backwards_range',
      detail: `The verse range ${reference.verseStart}-${reference.verseEnd} runs backwards.`,
    };
  }

  return null;
}

/**
 * Splits a memory verse into its quoted words and its trailing reference, which
 * the source documents run together on one line.
 */
export function splitMemoryVerse(line: string): { text: string | null; reference: string | null } {
  const trimmed = (line ?? '').trim();
  if (!trimmed) return { text: null, reference: null };

  const reference = parseReference(trimmed);
  if (!reference) return { text: trimmed, reference: null };

  const at = trimmed.indexOf(reference.raw);
  const before = trimmed.slice(0, at);
  const after = trimmed.slice(at + reference.raw.length);

  // The editions put the citation on either side of the quotation:
  //
  //   MEMORY VERSE: "Be strong and take heart" PSALM 31:24
  //   MEMORY VERSE: 2 Timothy 4:7 I have fought the good fight, I have...
  //
  // Only the first was handled, and anything citation-first was recorded as a
  // reference with no words at all — which in the 2027 edition meant the memory
  // verse was dropped from most of the year. Whichever side carries the text is
  // the verse; a bare citation leaves both sides empty and yields no words.
  // Each side is cleaned on the side that faced the citation, and a trailing
  // full stop is left alone: it ends the sentence far more often than it
  // separates the words from the reference.
  const beforeWords = before.replace(/[\s–—,;:\-(]+$/u, '').trim();
  const afterWords = after.replace(/^[\s–—,;:.\-)]+/u, '').trim();

  const words = beforeWords.length >= afterWords.length ? beforeWords : afterWords;

  return { text: words || null, reference: reference.raw };
}
