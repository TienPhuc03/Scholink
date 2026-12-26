import { z } from 'zod';

export const CreateTeamDtoSchema = z.object({
  competitionId: z.string().min(1),
  name: z.string().min(3, 'Tên đội ít nhất 3 ký tự').max(50),
  description: z.string().max(500).optional(),
  minSize: z.number().int().min(2).default(2),
  maxSize: z.number().int().min(2).default(5),
  avatarUrl: z.string().optional(),
  bannerImageUrl: z.string().optional(),
}).refine((dto) => dto.minSize <= dto.maxSize, {
  path: ['minSize'],
  message: 'Số thành viên tối thiểu không được lớn hơn tối đa',
});

export type CreateTeamDto = z.infer<typeof CreateTeamDtoSchema>;

export const UpdateTeamDtoSchema = z.object({
  name: z.string().min(3, 'Tên đội ít nhất 3 ký tự').max(50).optional(),
  description: z.string().max(500).optional(),
  minSize: z.number().int().min(2).optional(),
  maxSize: z.number().int().min(2).optional(),
  avatarUrl: z.string().optional(),
  bannerImageUrl: z.string().optional(),
});

export type UpdateTeamDto = z.infer<typeof UpdateTeamDtoSchema>;

export const CreateJoinRequestDtoSchema = z.object({
  message: z.string().max(300).optional(),
});

export type CreateJoinRequestDto = z.infer<typeof CreateJoinRequestDtoSchema>;

export const ReviewJoinRequestDtoSchema = z.object({
  decision: z.enum(['ACCEPT', 'REJECT']),
});

export type ReviewJoinRequestDto = z.infer<typeof ReviewJoinRequestDtoSchema>;

export const TransferLeaderDtoSchema = z.object({
  newLeaderId: z.string().min(1),
});

export type TransferLeaderDto = z.infer<typeof TransferLeaderDtoSchema>;

export const SendMessageDtoSchema = z.object({
  content: z.string().min(1, 'Nội dung tin nhắn không được rỗng').max(10 * 1024 * 1024, 'Nội dung tin nhắn không được vượt quá 10MB'),
  assetId: z.string().optional(),
  clientMsgId: z.string().optional(),
});

export type SendMessageDto = z.infer<typeof SendMessageDtoSchema>;

export const QueryMessagesDtoSchema = z.object({
  afterSeq: z.coerce.number().int().min(0).optional(),
  beforeSeq: z.coerce.number().int().min(1).optional(),
  limit: z.coerce.number().int().min(1).max(100).default(50),
});

export type QueryMessagesDto = z.infer<typeof QueryMessagesDtoSchema>;

export const MarkReadDtoSchema = z.object({
  lastReadSeq: z.number().int().min(0),
});

export type MarkReadDto = z.infer<typeof MarkReadDtoSchema>;

export const SubmitTeamConsentDtoSchema = z.object({
  snapshotId: z.string().min(1),
  payloadHash: z.string().min(64),
  profileVersion: z.number().int().min(1).default(1),
  rosterVersion: z.number().int().min(1),
  // F37: kept with the consent so the leader can pass each member's preview + Identity consent
  // to POST /applications (TEAM). Optional only for older clients; the commit fails without them.
  previewId: z.string().trim().min(1).optional(),
  identityConsentId: z.string().trim().min(1).optional(),
});

export type SubmitTeamConsentDto = z.infer<typeof SubmitTeamConsentDtoSchema>;
