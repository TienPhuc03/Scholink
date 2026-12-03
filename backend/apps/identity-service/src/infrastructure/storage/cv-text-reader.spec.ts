import { execFileSync } from 'child_process';
import * as path from 'path';
import { grayPng } from './cv-text-reader';

/**
 * unpdf loads pdf.js with a dynamic import, which Jest's VM refuses without
 * --experimental-vm-modules: run the reader in a plain Node process, as the service does.
 */
function readInNode(pdf: Uint8Array): { text: string; viaOcr: boolean; skills: string[] } | { error: string } {
  const code = `
    const { CvTextReader } = require('./apps/identity-service/src/infrastructure/storage/cv-text-reader');
    const { findSkillsInText } = require('./apps/identity-service/src/domain/cv-skills');
    new CvTextReader().read(new Uint8Array(Buffer.from(process.env.CV_PDF, 'base64')))
      .then((r) => console.log(JSON.stringify({ ...r, skills: findSkillsInText(r.text) })))
      .catch((e) => console.log(JSON.stringify({ error: String(e && e.message || e) })));`;
  const out = execFileSync(process.execPath, ['-r', 'ts-node/register/transpile-only', '-e', code], {
    cwd: path.resolve(__dirname, '../../../../..'),
    env: {
      ...process.env,
      CV_PDF: Buffer.from(pdf).toString('base64'),
      NODE_ENV: 'test',
    },
    encoding: 'utf8',
    timeout: 60000,
  });
  return JSON.parse(out.trim().split(/\r?\n/).pop());
}

/** Smallest valid PDF with one line of text per entry of [lines] (Helvetica, ASCII). */
function textPdf(lines: string[]): Uint8Array {
  const stream = lines.map((l, i) => `BT /F1 12 Tf 50 ${780 - i * 18} Td (${l}) Tj ET`).join('\n');
  const objects = [
    '<< /Type /Catalog /Pages 2 0 R >>',
    '<< /Type /Pages /Kids [3 0 R] /Count 1 >>',
    '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] /Contents 4 0 R /Resources << /Font << /F1 5 0 R >> >> >>',
    `<< /Length ${stream.length} >>\nstream\n${stream}\nendstream`,
    '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>',
  ];
  let pdf = '%PDF-1.4\n';
  const offsets: number[] = [];
  objects.forEach((body, i) => {
    offsets.push(pdf.length);
    pdf += `${i + 1} 0 obj\n${body}\nendobj\n`;
  });
  const xref = pdf.length;
  pdf += `xref\n0 ${objects.length + 1}\n0000000000 65535 f \n`;
  pdf += offsets.map((o) => `${String(o).padStart(10, '0')} 00000 n \n`).join('');
  pdf += `trailer\n<< /Size ${objects.length + 1} /Root 1 0 R >>\nstartxref\n${xref}\n%%EOF`;
  return new Uint8Array(Buffer.from(pdf, 'latin1'));
}

describe('CvTextReader', () => {
  it('reads the text layer of a PDF CV line by line, without OCR', () => {
    const pdf = textPdf([
      'TRAN VAN B - Software Engineer Intern',
      'SKILLS',
      'Python, React Native, Docker',
      'Teamwork; Communication',
      'EXPERIENCE',
      'Built REST APIs with NestJS and MongoDB at a startup for six months.',
    ]);
    const r = readInNode(pdf);
    expect(r).toMatchObject({ viaOcr: false });
    expect('skills' in r && r.skills).toEqual([
      'Python',
      'React Native',
      'Docker',
      'Làm việc nhóm',
      'Giao tiếp',
      // Outside the skills section, known skills come in catalog order.
      'NestJS',
      'REST API',
      'MongoDB',
    ]);
  });

  it('rejects bytes that are not a PDF', () => {
    const r = readInNode(new Uint8Array(Buffer.from('not a pdf')));
    expect('error' in r && r.error).toMatch(/pdf/i);
  });

  it('encodes a valid grayscale PNG for OCR', () => {
    const png = grayPng(2, 1, [255, 0, 0, 0, 255, 0], 3);
    expect(png.subarray(1, 4).toString('ascii')).toBe('PNG');
    expect(png.readUInt32BE(16)).toBe(2); // IHDR width
    expect(png[25]).toBe(0); // colour type grayscale
  });
});
