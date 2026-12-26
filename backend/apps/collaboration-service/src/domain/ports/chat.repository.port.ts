import { ChatRoom, Message } from '../chat.entity';

export interface OutboxRecord {
  id: string;
  aggregateType: string;
  aggregateId: string;
  eventType: string;
  payload: Record<string, any>;
  status: string;
  retryCount: number;
  nextRetryAt?: Date;
  error?: string;
  sentAt?: Date;
  createdAt: Date;
}

export interface IChatRepository {
  findRoomById(id: string): Promise<ChatRoom | null>;
  findRoomByRefId(refId: string): Promise<ChatRoom | null>;
  findRoomsByUser(userId: string): Promise<ChatRoom[]>;
  saveRoom(room: ChatRoom): Promise<void>;
  /** Saves name and participants only; the message counter is owned by saveMessageWithOutboxInTransaction. */
  updateRoom(room: ChatRoom): Promise<void>;

  // Monotonic seq and atomic message persistence in transaction
  findMessageByClientMsgId(roomId: string, senderId: string, clientMsgId: string): Promise<Message | null>;
  /** Oldest first. afterSeq: the messages right after it; otherwise the newest ones (before beforeSeq). */
  findMessagesByRoom(roomId: string, afterSeq?: number, limit?: number, beforeSeq?: number): Promise<Message[]>;
  saveMessageWithOutboxInTransaction(
    roomId: string,
    senderId: string,
    content: string,
    clientMsgId?: string,
    assetId?: string,
    outboxPayload?: any,
  ): Promise<{ message: Message; isDuplicate: boolean }>;

  // Read Receipts (Monotonic non-decreasing)
  updateReadReceipt(roomId: string, userId: string, lastReadSeq: number): Promise<void>;
  getReadReceipt(roomId: string, userId: string): Promise<number>;

  /**
   * Atomically decides whether [userId] gets a push for a new message in [roomId]: no when they
   * read the room within [activeMs] (they are in it), or were already pushed within [gapMs] and
   * have not read since. Records the push when yes. Optional: without it every message pushes.
   */
  claimChatNotification?(roomId: string, userId: string, activeMs: number, gapMs: number): Promise<boolean>;

  // Outbox Worker
  findPendingOutboxEvents(limit?: number): Promise<OutboxRecord[]>;
  markOutboxPublished(id: string): Promise<void>;
  markOutboxFailed(id: string, error: string, nextRetryAt: Date, retryCount: number): Promise<void>;
}

export const CHAT_REPOSITORY = 'CHAT_REPOSITORY';
