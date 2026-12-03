import { Injectable, Logger } from '@nestjs/common';
import * as zlib from 'zlib';

/** Pages read from a CV; a CV is 1–2 pages, and OCR costs ~3 s per page. */
const MAX_PAGES = 3;
/** Below this many letters the PDF has no usable text layer (a scan or a photo): run OCR. */
const MIN_TEXT_LETTERS = 80;

export interface CvText {
  readonly text: string;
  /** True when the text came from OCR of the page images, so it may hold recognition errors. */
  readonly viaOcr: boolean;
}

const CRC_TABLE = Array.from({ length: 256 }, (_, n) => {
  let c = n;
  for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
  return c >>> 0;
});

function crc32(buf: Buffer): number {
  let c = 0xffffffff;
  for (const x of buf) c = CRC_TABLE[(c ^ x) & 0xff] ^ (c >>> 8);
  return (c ^ 0xffffffff) >>> 0;
}

function pngChunk(type: string, data: Buffer): Buffer {
  const len = Buffer.alloc(4);
  len.writeUInt32BE(data.length);
  const typed = Buffer.concat([Buffer.from(type, 'ascii'), data]);
  const crc = Buffer.alloc(4);
  crc.writeUInt32BE(crc32(typed));
  return Buffer.concat([len, typed, crc]);
}

/** Grayscale PNG of decoded pixels (1, 3 or 4 channels), the input Tesseract takes. */
export function grayPng(width: number, height: number, pixels: ArrayLike<number>, channels: number): Buffer {
  const stride = width + 1;
  const raw = Buffer.alloc(stride * height);
  for (let y = 0; y < height; y++) {
    for (let x = 0; x < width; x++) {
      const i = (y * width + x) * channels;
      raw[y * stride + 1 + x] =
        channels < 3 ? pixels[i] : (pixels[i] * 299 + pixels[i + 1] * 587 + pixels[i + 2] * 114) / 1000;
    }
  }
  const header = Buffer.alloc(13);
  header.writeUInt32BE(width, 0);
  header.writeUInt32BE(height, 4);
  header[8] = 8; // bit depth; colour type 0 = grayscale
  return Buffer.concat([
    Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]),
    pngChunk('IHDR', header),
    pngChunk('IDAT', zlib.deflateSync(raw)),
    pngChunk('IEND', Buffer.alloc(0)),
  ]);
}

/**
 * Text of a PDF CV: its text layer, or OCR (Tesseract, Vietnamese model, which also reads
 * English) of the images on its pages when it is a scan. Runs one OCR at a time.
 * shortcut: a CV drawn as vector outlines (no text, no image) yields nothing; it would need a
 * page rasterizer (native canvas), add one only if such CVs show up.
 */
@Injectable()
export class CvTextReader {
  private readonly logger = new Logger(CvTextReader.name);
  private queue: Promise<unknown> = Promise.resolve();

  async read(pdfBytes: Uint8Array): Promise<CvText> {
    const { getDocumentProxy, getResolvedPDFJS } = await import('unpdf');
    const pdf = await getDocumentProxy(new Uint8Array(pdfBytes));
    try {
      const pages = Math.min(pdf.numPages, MAX_PAGES);
      const parts: string[] = [];
      for (let n = 1; n <= pages; n++) {
        const content = await (await pdf.getPage(n)).getTextContent();
        // hasEOL marks line ends; keeping them lets the skills heading be found line by line.
        parts.push(content.items.map((i: any) => (i.str ?? '') + (i.hasEOL ? '\n' : ' ')).join(''));
      }
      const text = parts.join('\n');
      if ((text.match(/\p{L}/gu) ?? []).length >= MIN_TEXT_LETTERS) return { text, viaOcr: false };

      const { OPS } = await getResolvedPDFJS();
      const images: Buffer[] = [];
      for (let n = 1; n <= pages; n++) {
        const page = await pdf.getPage(n);
        const ops = await page.getOperatorList();
        const names = ops.fnArray
          .map((fn: number, i: number) => (fn === OPS.paintImageXObject ? ops.argsArray[i][0] : null))
          .filter((name: string | null): name is string => Boolean(name));
        const decoded: any[] = await Promise.all(
          names.map((name: string) => new Promise((resolve) => page.objs.get(name, resolve))),
        );
        // Logos and watermarks are small: read the images that can hold body text.
        for (const img of decoded) {
          if (!img?.data || img.width < 300 || img.height < 300) continue;
          images.push(grayPng(img.width, img.height, img.data, img.data.length / (img.width * img.height)));
        }
      }
      if (images.length === 0) return { text, viaOcr: false };
      return { text: await this.ocr(images), viaOcr: true };
    } finally {
      // Frees pdf.js workers and caches; the CJS typings of unpdf leave destroy() out.
      await (pdf as unknown as { destroy?: () => Promise<void> }).destroy?.();
    }
  }

  private ocr(images: Buffer[]): Promise<string> {
    const run = this.queue.then(async () => {
      const started = Date.now();
      const { createWorker } = await import('tesseract.js');
      // eslint-disable-next-line @typescript-eslint/no-require-imports
      const vie = require('@tesseract.js-data/vie') as {
        langPath: string;
        gzip: boolean;
      };
      const worker = await createWorker('vie', 1, {
        langPath: vie.langPath,
        gzip: vie.gzip,
        cacheMethod: 'none',
      });
      try {
        const texts: string[] = [];
        for (const image of images) texts.push((await worker.recognize(image)).data.text);
        this.logger.log(`OCR CV: ${images.length} ảnh trong ${Date.now() - started} ms`);
        return texts.join('\n');
      } finally {
        await worker.terminate();
      }
    });
    this.queue = run.catch(() => undefined);
    return run;
  }
}
