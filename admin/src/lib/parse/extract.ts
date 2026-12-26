/**
 * Turns an uploaded file into plain text for the parser.
 *
 * Three formats, because the editions arrive in whatever Word last saved:
 *
 *   .docx  zipped OOXML. mammoth gives clean paragraph-separated text.
 *   .txt   straight through.
 *   .doc   the Word 97 binary format, parsed here.
 *
 * The .doc path is the one worth explaining. The text in a Word 97 document is
 * not stored contiguously: it lives in "pieces" listed by a piece table, each
 * piece either 8-bit Windows-1252 or 16-bit UTF-16, scattered through the
 * stream in whatever order editing left them. Walking the piece table is the
 * only way to recover the text IN READING ORDER. The tempting shortcut —
 * scanning the stream for runs of printable bytes — returns the right words in
 * the wrong order, which for 365 dated entries means devotionals silently
 * assigned to the wrong days. That is the exact failure this whole import
 * pipeline exists to prevent, so the shortcut is not an option.
 */

// Type-only, so these erase at compile time and cost the bundle nothing. The
// readers themselves are imported on demand below: between them mammoth and cfb
// are most of the JavaScript in this app, and nobody needs either until they
// choose a file. Loading them eagerly would make every page of the management
// app pay for a screen that is used once a year.
import type * as CFBTypes from 'cfb';

export type SourceKind = 'docx' | 'doc' | 'txt';

export interface Extraction {
  text: string;
  kind: SourceKind;
  /** Set when the text was recovered by a fallback, so the parse is less trustworthy. */
  degraded: boolean;
  /** Explains a degraded extraction, for the reviewer. */
  note?: string;
}

export async function extractText(file: File): Promise<Extraction> {
  const name = file.name.toLowerCase();

  if (name.endsWith('.txt') || name.endsWith('.md')) {
    return { text: normaliseText(await file.text()), kind: 'txt', degraded: false };
  }

  const buffer = await file.arrayBuffer();
  const bytes = new Uint8Array(buffer);

  if (name.endsWith('.docx') || isZip(bytes)) {
    const mammoth = await import('mammoth');
    const result = await mammoth.extractRawText({ arrayBuffer: buffer });
    return { text: normaliseText(result.value), kind: 'docx', degraded: false };
  }

  if (name.endsWith('.doc') || isOle2(bytes)) {
    return extractLegacyDoc(bytes);
  }

  throw new Error(
    `Cannot read "${file.name}". Upload a .doc, .docx or .txt file — ` +
      'if Word saved it as something else, use File ‣ Save As and pick Word Document.',
  );
}

/** PK\x03\x04 — a zip, so OOXML. */
function isZip(bytes: Uint8Array): boolean {
  return bytes[0] === 0x50 && bytes[1] === 0x4b && bytes[2] === 0x03 && bytes[3] === 0x04;
}

/** D0 CF 11 E0 A1 B1 1A E1 — an OLE2 compound file, so a legacy .doc. */
function isOle2(bytes: Uint8Array): boolean {
  const magic = [0xd0, 0xcf, 0x11, 0xe0, 0xa1, 0xb1, 0x1a, 0xe1];
  return magic.every((byte, i) => bytes[i] === byte);
}

// ----------------------------------------------------------------- Word 97

/** Offsets into the FIB. See MS-DOC; named here so the reads below read. */
const FIB_FLAGS = 0x000a; // bit 0x0200 picks 1Table over 0Table
const FIB_CCP_TEXT = 0x004c; // characters in the body, excluding footnotes etc.
const FIB_FC_CLX = 0x01a2; // where the piece table lives in the Table stream
const FIB_LCB_CLX = 0x01a6;

const CLX_PRC = 0x01;
const CLX_PCDT = 0x02;
const PCD_SIZE = 8;
const FC_COMPRESSED = 0x4000_0000;

async function extractLegacyDoc(bytes: Uint8Array): Promise<Extraction> {
  const CFB = await import('cfb');

  let container: CFBTypes.CFB$Container;
  try {
    container = CFB.read(bytes, { type: 'array' });
  } catch (cause) {
    throw new Error(
      'That .doc file could not be opened. It may be corrupt, or password protected.',
      { cause },
    );
  }

  const word = streamOf(CFB, container, 'WordDocument');
  if (!word) {
    throw new Error('That file is an OLE2 container but holds no Word document.');
  }

  const fib = new DataView(word.buffer, word.byteOffset, word.byteLength);

  const useTable1 = (fib.getUint16(FIB_FLAGS, true) & 0x0200) !== 0;
  const table = streamOf(CFB, container, useTable1 ? '1Table' : '0Table');

  const ccpText = fib.getUint32(FIB_CCP_TEXT, true);
  const fcClx = fib.getUint32(FIB_FC_CLX, true);
  const lcbClx = fib.getUint32(FIB_LCB_CLX, true);

  if (!table || lcbClx === 0 || fcClx + lcbClx > table.byteLength) {
    return {
      ...salvageContiguous(word, fib, ccpText),
      kind: 'doc',
      degraded: true,
      note:
        'This .doc has no readable piece table, so the text was recovered from the ' +
        'document stream directly. Entry order and spacing may be wrong — check the ' +
        'dates especially carefully, or re-save the file as .docx and upload that.',
    };
  }

  const pieces = readPieceTable(table.subarray(fcClx, fcClx + lcbClx));
  if (!pieces) {
    return {
      ...salvageContiguous(word, fib, ccpText),
      kind: 'doc',
      degraded: true,
      note:
        'The piece table in this .doc could not be read, so the text was recovered ' +
        'from the document stream directly. Check the dates carefully, or re-save ' +
        'the file as .docx and upload that.',
    };
  }

  const text = readPieces(word, pieces, ccpText);
  return { text: normaliseText(cleanWordControls(text)), kind: 'doc', degraded: false };
}

function streamOf(
  cfb: typeof CFBTypes,
  container: CFBTypes.CFB$Container,
  name: string,
): Uint8Array | null {
  const entry = cfb.find(container, name);
  if (!entry?.content) return null;
  const content = entry.content as Uint8Array | number[];
  return content instanceof Uint8Array ? content : Uint8Array.from(content);
}

interface Piece {
  /** Character position of the start of this piece in the document. */
  cp: number;
  /** How many characters it holds. */
  length: number;
  /** Byte offset into the WordDocument stream. */
  offset: number;
  /** Windows-1252 when true, UTF-16LE when false. */
  compressed: boolean;
}

/**
 * Reads the Clx: zero or more Prc blocks, then the Pcdt holding the piece table.
 */
function readPieceTable(clx: Uint8Array): Piece[] | null {
  const view = new DataView(clx.buffer, clx.byteOffset, clx.byteLength);
  let at = 0;

  // Skip the property blocks that may precede the piece table.
  while (at < clx.byteLength && clx[at] === CLX_PRC) {
    if (at + 3 > clx.byteLength) return null;
    const cbGrpprl = view.getInt16(at + 1, true);
    if (cbGrpprl < 0) return null;
    at += 1 + 2 + cbGrpprl;
  }

  if (at >= clx.byteLength || clx[at] !== CLX_PCDT) return null;
  at += 1;
  if (at + 4 > clx.byteLength) return null;

  const lcb = view.getUint32(at, true);
  at += 4;
  if (lcb < 4 + PCD_SIZE || at + lcb > clx.byteLength) return null;

  // A PlcPcd is (n+1) character positions followed by n 8-byte descriptors.
  const count = Math.floor((lcb - 4) / (4 + PCD_SIZE));
  if (count <= 0) return null;

  const cpAt = at;
  const pcdAt = at + (count + 1) * 4;

  const pieces: Piece[] = [];
  for (let i = 0; i < count; i++) {
    const cp = view.getUint32(cpAt + i * 4, true);
    const cpNext = view.getUint32(cpAt + (i + 1) * 4, true);
    if (cpNext <= cp) continue;

    // Bytes 2..5 of the descriptor hold the FcCompressed.
    const raw = view.getUint32(pcdAt + i * PCD_SIZE + 2, true);
    const compressed = (raw & FC_COMPRESSED) !== 0;
    const fc = raw & ~FC_COMPRESSED & 0x3fff_ffff;

    pieces.push({
      cp,
      length: cpNext - cp,
      offset: compressed ? Math.floor(fc / 2) : fc,
      compressed,
    });
  }

  return pieces.length > 0 ? pieces : null;
}

const CP1252 = new TextDecoder('windows-1252');
const UTF16 = new TextDecoder('utf-16le');

/**
 * Concatenates the pieces in character order, stopping at the end of the body.
 * Pieces past `ccpText` belong to footnotes, headers and annotations, which are
 * not devotional content.
 */
function readPieces(word: Uint8Array, pieces: Piece[], ccpText: number): string {
  const ordered = [...pieces].sort((a, b) => a.cp - b.cp);
  const out: string[] = [];

  for (const piece of ordered) {
    if (ccpText > 0 && piece.cp >= ccpText) break;

    const wanted = ccpText > 0 ? Math.min(piece.length, ccpText - piece.cp) : piece.length;
    if (wanted <= 0) continue;

    const byteLength = piece.compressed ? wanted : wanted * 2;
    const end = piece.offset + byteLength;
    if (piece.offset < 0 || end > word.byteLength) continue; // skip a piece pointing outside

    const slice = word.subarray(piece.offset, end);
    out.push(piece.compressed ? CP1252.decode(slice) : UTF16.decode(slice));
  }

  return out.join('');
}

/**
 * Last resort when the piece table is unusable: decode the body range named by
 * the FIB as Windows-1252. Correct for documents Word never re-edited, and
 * wrong-but-legible otherwise, which is why callers mark it degraded.
 */
function salvageContiguous(
  word: Uint8Array,
  fib: DataView,
  ccpText: number,
): { text: string } {
  const fcMin = fib.getUint32(0x0018, true);
  const start = fcMin > 0 && fcMin < word.byteLength ? fcMin : 0x0800;
  const end = Math.min(word.byteLength, ccpText > 0 ? start + ccpText : word.byteLength);
  const slice = word.subarray(Math.min(start, word.byteLength), end);
  return { text: normaliseText(cleanWordControls(CP1252.decode(slice))) };
}

/**
 * Strips Word's in-band control characters.
 *
 * Field codes are the interesting case: a field is begin(0x13) instruction
 * separator(0x14) result end(0x15), and the instruction is machine text like
 * `PAGE \* MERGEFORMAT`. Dropping begin-to-separator keeps the visible result
 * and discards the plumbing — without this, page numbers and their field codes
 * land in the middle of devotional text.
 */
function cleanWordControls(text: string): string {
  let out = '';
  let inFieldInstruction = false;

  for (const char of text) {
    const code = char.codePointAt(0) ?? 0;

    if (code === 0x13) {
      inFieldInstruction = true;
      continue;
    }
    if (code === 0x14) {
      inFieldInstruction = false;
      continue;
    }
    if (code === 0x15) continue;
    if (inFieldInstruction) continue;

    switch (code) {
      case 0x07: // cell or row mark
      case 0x0b: // line break
      case 0x0c: // page break
      case 0x0d: // paragraph mark
        out += '\n';
        break;
      case 0x1e: // non-breaking hyphen
        out += '-';
        break;
      case 0x00:
      case 0x01: // picture
      case 0x02: // footnote reference
      case 0x05: // annotation reference
      case 0x08: // drawn object
      case 0x1f: // optional hyphen
        break;
      case 0x00a0: // non-breaking space
        out += ' ';
        break;
      default:
        out += code < 0x20 && code !== 0x09 && code !== 0x0a ? '' : char;
    }
  }

  return out;
}

/** One canonical shape for text from any of the three readers. */
export function normaliseText(text: string): string {
  return text
    .replace(/\r\n?/g, '\n')
    .replace(/ /g, ' ')
    .replace(/[‘’]/g, "'")
    .replace(/[“”]/g, '"')
    .replace(/[ \t]+/g, ' ')
    .replace(/ *\n */g, '\n')
    .replace(/\n{3,}/g, '\n\n')
    .trim();
}
