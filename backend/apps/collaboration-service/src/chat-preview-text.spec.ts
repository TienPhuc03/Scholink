import { chatPreviewText } from './infrastructure/workers/chat-outbox-worker.service';

describe('chatPreviewText (push body of a chat message)', () => {
  it('never shows the base64 of an attachment', () => {
    expect(chatPreviewText('[image]/9j/4AAQSkZJRgABAQ[/image]')).toBe('📷 Hình ảnh');
    expect(chatPreviewText('[file:CV.pdf]JVBERi0xLjc[/file]')).toBe('📎 Tệp đính kèm');
    expect(chatPreviewText('Chào cả nhóm')).toBe('Chào cả nhóm');
    expect(chatPreviewText(undefined)).toBe('Bạn có tin nhắn mới');
  });
});
