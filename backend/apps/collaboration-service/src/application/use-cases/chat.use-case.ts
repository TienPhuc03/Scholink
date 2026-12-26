import { Injectable, Inject, Logger, Optional } from '@nestjs/common';
import * as crypto from 'crypto';
import { IChatRepository, CHAT_REPOSITORY } from '../../domain/ports/chat.repository.port';
import { ITeamRepository, TEAM_REPOSITORY } from '../../domain/ports/team.repository.port';
import { IIdentityClientPort, IDENTITY_CLIENT } from '../../domain/ports/identity-client.port';
import { Message, ChatRoom } from '../../domain/chat.entity';
import { SendMessageDto, QueryMessagesDto, MarkReadDto } from '../dtos/collaboration.dto';
import { DomainException, ErrorCode } from '@shared';

@Injectable()
export class ChatUseCase {
  private readonly logger = new Logger(ChatUseCase.name);

  constructor(
    @Inject(CHAT_REPOSITORY) private readonly chatRepo: IChatRepository,
    @Inject(TEAM_REPOSITORY) private readonly teamRepo: ITeamRepository,
    @Optional()
    @Inject(IDENTITY_CLIENT)
    private readonly identityClient?: IIdentityClientPort,
  ) {}

  /** Names and avatars of everyone in my rooms, one batch call; empty when Identity is down. */
  private async memberProfiles(studentIds: string[]) {
    const map = new Map<string, { studentId: string; fullName?: string; avatarUrl?: string }>();
    if (studentIds.length === 0 || !this.identityClient?.getProfileViews) return map;
    try {
      const profiles = await this.identityClient.getProfileViews(studentIds, 'TEAMMATES');
      for (const p of profiles as Array<{ studentId?: string; fullName?: string; avatarUrl?: string }>) {
        if (p?.studentId) {
          map.set(p.studentId, {
            studentId: p.studentId,
            fullName: p.fullName || undefined,
            avatarUrl: p.avatarUrl || undefined,
          });
        }
      }
    } catch (err: any) {
      this.logger.warn(`Không lấy được tên thành viên phòng chat: ${err.message}`);
    }
    return map;
  }

  async getMyRooms(userId: string) {
    const rooms = await this.chatRepo.findRoomsByUser(userId);
    const profiles = await this.memberProfiles(Array.from(new Set(rooms.flatMap((r) => r.participants))));
    const result = await Promise.all(
      rooms.map(async (r) => {
        const lastRead = await this.chatRepo.getReadReceipt(r.id, userId);
        const unreadCount = Math.max(0, r.lastSeq - lastRead);
        let name = r.props.name;
        if (!name && r.type === 'TEAM' && r.refId) {
          const team = await this.teamRepo.findById(r.refId);
          if (team) {
            name = team.props.name;
          }
        }
        return {
          ...r.props,
          id: r.id,
          name: name || (r.type === 'TEAM' ? 'Phòng đội thi' : 'Trò chuyện'),
          title: name || (r.type === 'TEAM' ? 'Phòng đội thi' : 'Trò chuyện'),
          lastReadSeq: lastRead,
          unreadCount,
          members: r.participants.map((id) => profiles.get(id) ?? { studentId: id }),
        };
      }),
    );
    return result;
  }

  async getMessages(roomId: string, userId: string, query: Partial<QueryMessagesDto>) {
    const room = await this.chatRepo.findRoomById(roomId);
    if (!room) {
      throw DomainException.notFound('Phòng chat');
    }

    await this.assertMemberPermission(room, userId);

    const messages = await this.chatRepo.findMessagesByRoom(
      roomId,
      query.afterSeq,
      query.limit,
      query.beforeSeq,
    );
    return {
      roomId,
      roomLastSeq: room.lastSeq,
      messages: messages.map((m) => ({ ...m.props, id: m.id })),
      count: messages.length,
    };
  }

  async sendMessage(roomId: string, senderId: string, dto: SendMessageDto) {
    const room = await this.chatRepo.findRoomById(roomId);
    if (!room) {
      throw DomainException.notFound('Phòng chat');
    }

    // 1. Check user permission (must be active room participant & team member if team room)
    await this.assertMemberPermission(room, senderId);

    // 2. Validate max text length (4,000 chars for text, 10MB for base64 images)
    // Attachments travel inline as base64: [image]...[/image] or [file:<url-encoded name>]...[/file]
    const isImage =
      (dto.content.startsWith('[image]') && dto.content.endsWith('[/image]')) ||
      (dto.content.startsWith('[file:') && dto.content.endsWith('[/file]'));
    if (!isImage && dto.content && dto.content.length > 4000) {
      throw new DomainException(
        ErrorCode.VALIDATION_ERROR,
        'Nội dung tin nhắn không được vượt quá 4.000 ký tự',
        400,
      );
    }
    if (isImage && dto.content.length > 10 * 1024 * 1024) {
      throw new DomainException(
        ErrorCode.VALIDATION_ERROR,
        'Dung lượng hình ảnh vượt quá giới hạn cho phép (tối đa 10MB)',
        400,
      );
    }

    // 3. Atomically persist message + seq + outbox in transaction with idempotency check
    const { message, isDuplicate } = await this.chatRepo.saveMessageWithOutboxInTransaction(
      roomId,
      senderId,
      dto.content,
      dto.clientMsgId,
      dto.assetId,
      {
        type: room.type,
        refId: room.refId,
        participants: room.participants,
      },
    );

    return {
      ...message.props,
      id: message.id,
      isDuplicate,
    };
  }

  async markAsRead(roomId: string, userId: string, dto: MarkReadDto) {
    const room = await this.chatRepo.findRoomById(roomId);
    if (!room) {
      throw DomainException.notFound('Phòng chat');
    }

    await this.assertMemberPermission(room, userId);

    // Monotonic non-decreasing read cursor update
    await this.chatRepo.updateReadReceipt(roomId, userId, dto.lastReadSeq);

    return {
      roomId,
      userId,
      lastReadSeq: dto.lastReadSeq,
    };
  }

  async createDirectRoom(callerId: string, targetUserId: string) {
    if (typeof targetUserId !== 'string' || !targetUserId.trim()) {
      throw new DomainException(ErrorCode.VALIDATION_ERROR, 'Thiếu targetUserId', 400);
    }
    if (callerId === targetUserId) {
      throw new DomainException(ErrorCode.STATE_CONFLICT, 'Không thể tạo phòng chat với chính mình', 400);
    }

    const myRooms = await this.chatRepo.findRoomsByUser(callerId);
    const existing = myRooms.find((r) => r.type === 'DIRECT' && r.participants.includes(targetUserId));
    if (existing) {
      return { ...existing.props, id: existing.id };
    }

    const room = new ChatRoom(`room_${crypto.randomUUID()}`, {
      type: 'DIRECT',
      participants: [callerId, targetUserId],
      lastSeq: 0,
    });

    await this.chatRepo.saveRoom(room);
    return { ...room.props, id: room.id };
  }

  /**
   * MQTT Auth & ACL Verification:
   * Checks whether the user is authorized to connect or subscribe/publish to a specific MQTT topic.
   * Immediately revokes permission if team membership has ended.
   */
  async validateMqttAcl(
    userId: string,
    topic: string,
    action: 'subscribe' | 'publish',
  ): Promise<{ allowed: boolean; reason?: string }> {
    // Apps only listen: messages go through REST, so a client that could publish could forge a sender.
    if (action === 'publish') {
      return { allowed: false, reason: 'Clients cannot publish' };
    }

    // 1. Personal user topics: users/{userId}/# (what the app and the push publisher use) or scholink/users/{userId}/#
    if (topic.startsWith(`users/${userId}/`) || topic.startsWith(`scholink/users/${userId}/`)) {
      return { allowed: true };
    }

    // 2. Chat Room topics: scholink/rooms/{roomId}/# or rooms/{roomId}/#
    const roomMatch = topic.match(/^(?:scholink\/)?rooms\/([^/]+)/);
    if (roomMatch) {
      const roomId = roomMatch[1];
      const room = await this.chatRepo.findRoomById(roomId);
      if (!room) {
        return { allowed: false, reason: 'Room not found' };
      }

      // Check if user is in participants
      if (!room.participants.includes(userId)) {
        return { allowed: false, reason: 'User is not a participant in this room' };
      }

      // If team room, check active membership
      if (room.type === 'TEAM' && room.refId) {
        const team = await this.teamRepo.findById(room.refId);
        if (!team) {
          return { allowed: false, reason: 'Team not found' };
        }
        const isMember = team.members.some((m) => m.studentId === userId);
        if (!isMember) {
          return { allowed: false, reason: 'Membership revoked' };
        }
      }

      return { allowed: true };
    }

    return { allowed: false, reason: 'Topic not permitted' };
  }

  private async assertMemberPermission(room: ChatRoom, userId: string): Promise<void> {
    if (!room.participants.includes(userId)) {
      throw new DomainException(
        ErrorCode.FORBIDDEN_RESOURCE,
        'Bạn không ở trong phòng chat này (ACL)',
        403,
      );
    }

    // If it's a team room, verify team membership is still active
    if (room.type === 'TEAM' && room.refId) {
      const team = await this.teamRepo.findById(room.refId);
      if (team) {
        const isMember = team.members.some((m) => m.studentId === userId);
        if (!isMember) {
          throw new DomainException(
            ErrorCode.FORBIDDEN_RESOURCE,
            'Tư cách thành viên đội thi của bạn đã bị thu hồi (ACL)',
            403,
          );
        }
      }
    }
  }
}
