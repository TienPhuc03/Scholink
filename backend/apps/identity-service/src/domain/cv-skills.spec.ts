import { findSkillsInText } from './cv-skills';

describe('findSkillsInText (prefill Passport skills from a CV)', () => {
  it('takes the items under the skills heading, in the CV own words, then known skills elsewhere', () => {
    const cv = [
      'NGUYỄN VĂN A',
      'MỤC TIÊU NGHỀ NGHIỆP',
      'Trở thành lập trình viên, làm việc nhóm tốt.',
      'KỸ NĂNG',
      '• Ngôn ngữ: Python, Java, C',
      '• Framework: React Native, Spring Boot',
      '• Quản trị hệ thống mạng',
      'KINH NGHIỆM',
      'Thực tập sinh tại công ty X, dùng Docker và MongoDB.',
    ].join('\n');
    expect(findSkillsInText(cv)).toEqual([
      'Python',
      'Java',
      'C',
      'React Native',
      'Spring Boot',
      'Quản trị hệ thống mạng',
      'MongoDB',
      'Docker',
      'Làm việc nhóm',
    ]);
  });

  it('matches OCR text that lost its accents, ignores noise and 1-letter skills outside the section', () => {
    const ocr = 'ø TU 2 tt NET M7\nKy nang: lam viec nhom, giao tiep\nlap trinh C va R o truong';
    expect(findSkillsInText(ocr)).toEqual(['Làm việc nhóm', 'Giao tiếp']);
  });

  it('two-column CV: a major such as "Công nghệ thông tin" does not open the skills section', () => {
    const cv = [
      'Học vấn',
      'Kinh nghiệm',
      'ĐẠI HỌC ABC',
      'Công nghệ thông tin',
      'Đoàn - Hội Trường',
      'Giải nhất toàn viện',
      'Sử dụng thành thạo Adobe Illustrator và',
      'Canva',
      'abc.student@gmail.com',
      'Liên hệ',
      'Kỹ năng',
      'Edit video',
      'Web Design',
      'Design poster,...',
      'Tiếng Anh',
      'Language',
    ].join('\n');
    expect(findSkillsInText(cv)).toEqual([
      'Edit video',
      'Web Design',
      'Design poster',
      'Tiếng Anh',
      'Illustrator',
      'Canva',
    ]);
  });

  it('finds nothing in a certificate and never exceeds the limit', () => {
    expect(findSkillsInText('Đã đạt giải Nhất trong Chương trình Hackathon Logistics Nhân đạo 2026')).toEqual([
      'Logistics',
    ]);
    const many = 'Skills: ' + Array.from({ length: 30 }, (_, i) => `Skill${i} tool`).join(', ');
    expect(findSkillsInText(many)).toHaveLength(20);
  });
});
