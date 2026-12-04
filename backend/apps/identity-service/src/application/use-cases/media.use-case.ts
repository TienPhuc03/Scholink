import { Injectable, Inject, Optional } from '@nestjs/common';
import * as crypto from 'crypto';
import {
  DomainException,
  ErrorCode,
  CryptoService,
  CreateUploadUrlDto,
  CompleteUploadDto,
} from '@shared';
import { IPassportRepository, PASSPORT_REPOSITORY } from '../../domain/ports/passport.repository.port';
import { MediaAsset } from '../../domain/media-asset.entity';
import { ObjectStorageService } from '../../infrastructure/storage/object-storage.service';
import { CvTextReader } from '../../infrastructure/storage/cv-text-reader';
import { findSkillsInText } from '../../domain/cv-skills';

const UPLOAD_URL_TTL_SECONDS = 900; // 15 phút theo SRS FR-PROF-04
const DOWNLOAD_URL_TTL_SECONDS = 300;
// Avatars are shown on every screen for a whole session and are not a sensitive document.
const AVATAR_URL_TTL_SECONDS = 24 * 3600;
const linkTtl = (asset: MediaAsset) =>
  asset.category === 'AVATAR' ? AVATAR_URL_TTL_SECONDS : DOWNLOAD_URL_TTL_SECONDS;
// Largest category limit (PITCH_VIDEO 20MB) plus one byte, so an oversized upload is still detected.
const MAX_SCAN_BYTES = 20 * 1024 * 1024 + 1;

@Injectable()
export class MediaUseCase {
  constructor(
    @Inject(PASSPORT_REPOSITORY) private readonly passportRepo: IPassportRepository,
    private readonly cryptoService: CryptoService,
    @Optional() private readonly storage?: ObjectStorageService,
    @Optional() private readonly cvReader?: CvTextReader,
  ) {}

  /**
   * Skills read from my Passport CV (text layer, or OCR of a scan) for the edit form to prefill.
   * Nothing is saved: the student reviews, edits or removes them first.
   */
  async suggestSkillsFromCv(studentId: string) {
    const passport = await this.passportRepo.findByStudentId(studentId);
    const assetId = passport?.props.cvAssetId?.trim();
    if (!assetId) {
      throw new DomainException(ErrorCode.VALIDATION_ERROR, 'Bạn chưa tải CV (PDF) lên Passport', 400);
    }
    const asset = await this.passportRepo.findMediaAssetById(assetId);
    if (!asset) throw DomainException.notFound('MediaAsset');
    asset.assertUsableBy(studentId);
    if (!this.storage?.enabled || !this.cvReader) {
      throw new DomainException(ErrorCode.UPSTREAM_UNAVAILABLE, 'Máy chủ chưa bật kho lưu trữ tệp nên chưa đọc được CV', 503);
    }
    const stored = await this.storage.read(asset.objectKey, MAX_SCAN_BYTES);
    if (!stored) {
      throw DomainException.conflict(ErrorCode.ASSET_NOT_AVAILABLE, 'CV chưa có trên kho lưu trữ, hãy tải CV lên lại');
    }
    let read: { text: string; viaOcr: boolean };
    try {
      read = await this.cvReader.read(stored.bytes);
    } catch {
      throw new DomainException(ErrorCode.VALIDATION_ERROR, 'Không đọc được nội dung tệp CV (PDF lỗi hoặc có mật khẩu)', 422);
    }
    return Object.freeze({
      skills: findSkillsInText(read.text),
      source: read.viaOcr ? 'OCR' : 'TEXT',
      cvFileName: asset.fileName,
    });
  }

  /**
   * Bước 1 (FR-PROF-04): Kiểm tra MIME type và dung lượng tối đa tại biên,
   * tạo bản ghi MediaAsset ở trạng thái UPLOADING và cấp Presigned Upload URL.
   */
  async createUploadUrl(ownerId: string, dto: CreateUploadUrlDto) {
    if (!ownerId || !ownerId.trim()) {
      throw new DomainException(ErrorCode.UNAUTHENTICATED, 'Yêu cầu đăng nhập để tải tệp lên', 401);
    }
    this.requireProductionStorage();

    const assetId = `ast_${crypto.randomUUID()}`;
    const asset = MediaAsset.createInitiated({
      id: assetId,
      ownerId: ownerId.trim(),
      category: dto.category,
      fileName: dto.fileName,
      mimeType: dto.mimeType,
      sizeBytes: dto.sizeBytes,
      sha256: dto.sha256,
    });

    await this.passportRepo.saveMediaAsset(asset);

    const expiresAtEpoch = Math.floor(Date.now() / 1000) + UPLOAD_URL_TTL_SECONDS;
    const uploadToken = this.cryptoService
      .sha256(`${asset.id}:${asset.ownerId}:${asset.objectKey}:${expiresAtEpoch}`)
      .slice(0, 32);
    // Without a configured bucket (unit tests) the URL is a placeholder and nothing is stored.
    const uploadUrl = this.storage?.enabled
      ? this.storage.presignUpload(asset.objectKey, UPLOAD_URL_TTL_SECONDS)
      : `https://storage.scholink.edu.vn/${asset.objectKey}?token=${uploadToken}&expires=${expiresAtEpoch}`;

    return Object.freeze({
      assetId: asset.id,
      ownerId: asset.ownerId,
      category: asset.category,
      fileName: asset.fileName,
      mimeType: asset.mimeType,
      sizeBytes: asset.sizeBytes,
      objectKey: asset.objectKey,
      uploadUrl,
      status: asset.status,
      expiresInSeconds: UPLOAD_URL_TTL_SECONDS,
    });
  }

  /**
   * Bước 2 (FR-PROF-04): Xác nhận hoàn tất tải lên, kiểm tra quyền sở hữu (ownerId),
   * đối chiếu chữ ký nhị phân (Magic Bytes) và quét mã độc (EICAR / Embedded JS).
   * Chỉ khi an toàn tuyệt đối mới chuyển sang READY; nếu vi phạm chuyển sang REJECTED.
   */
  async completeUpload(ownerId: string, assetId: string, dto: Partial<CompleteUploadDto> = {}) {
    this.requireProductionStorage();
    const asset = await this.passportRepo.findMediaAssetById(assetId);
    if (!asset) {
      throw DomainException.notFound('MediaAsset');
    }

    // With real storage the scan runs on the stored bytes, never on what the client reports.
    let scan = dto;
    if (this.storage?.enabled && asset.ownerId === ownerId && asset.status === 'UPLOADING') {
      const stored = await this.storage.read(asset.objectKey, MAX_SCAN_BYTES);
      if (!stored) {
        throw DomainException.conflict(
          ErrorCode.ASSET_NOT_AVAILABLE,
          'Chưa nhận được tệp trên kho lưu trữ. Hãy tải tệp lên bằng uploadUrl rồi xác nhận lại.',
        );
      }
      scan = {
        fileHeaderHex: stored.bytes.subarray(0, 16).toString('hex'),
        sampleContent: stored.bytes.toString('latin1'),
        actualSizeBytes: stored.sizeBytes,
      };
    }

    const { updatedAsset, rejectionReason } = asset.inspectAndComplete({
      actorId: ownerId,
      fileHeaderHex: scan.fileHeaderHex,
      sampleContent: scan.sampleContent,
      actualSizeBytes: scan.actualSizeBytes,
    });

    await this.passportRepo.updateMediaAsset(updatedAsset);

    if (rejectionReason) {
      throw DomainException.unprocessable(ErrorCode.MALICIOUS_FILE_DETECTED, rejectionReason);
    }

    return this.toResponse(updatedAsset);
  }

  private requireProductionStorage(): void {
    if (process.env.NODE_ENV === 'production' && !this.storage?.enabled) {
      throw new DomainException(
        ErrorCode.ASSET_NOT_AVAILABLE,
        'Kho tệp hiện không khả dụng',
        503,
      );
    }
  }

  /**
   * Bước 3: Truy vấn thông tin tệp minh chứng (chỉ chủ sở hữu mới có quyền xem).
   */
  async getMediaAsset(ownerId: string, assetId: string) {
    const asset = await this.passportRepo.findMediaAssetById(assetId);
    if (!asset) {
      throw DomainException.notFound('MediaAsset');
    }

    if (asset.ownerId !== ownerId) {
      throw DomainException.forbidden('Bạn không có quyền truy cập tệp minh chứng của người khác');
    }

    // Short-lived links for the owner only; empty until the file passed the scan.
    const ready = this.storage?.enabled && asset.status === 'READY';
    const link = (inline: boolean) =>
      ready ? this.storage.presignDownload(asset.objectKey, linkTtl(asset), asset.fileName, inline) : '';
    return Object.freeze({
      ...this.toResponse(asset),
      downloadUrl: link(false),
      viewUrl: link(true),
    });
  }

  /**
   * A READY file of a Passport with short-lived links, for a caller that is already allowed to
   * see it (the owner, or a viewer the field visibility lets in). Links are empty without a
   * bucket, since then no bytes were stored.
   */
  async fileLink(assetId?: string) {
    if (!assetId) return undefined;
    const asset = await this.passportRepo.findMediaAssetById(assetId);
    if (!asset || asset.status !== 'READY') return undefined;
    // A file "uploaded" while storage was simulated has no bytes in the bucket: no link to a 404.
    const stored = Boolean(this.storage?.enabled) && (await this.storage.exists(asset.objectKey));
    const link = (inline: boolean) =>
      stored ? this.storage.presignDownload(asset.objectKey, linkTtl(asset), asset.fileName, inline) : '';
    return Object.freeze({
      assetId: asset.id,
      fileName: asset.fileName,
      mimeType: asset.mimeType,
      sizeBytes: asset.sizeBytes,
      viewUrl: link(true),
      downloadUrl: link(false),
    });
  }

  /**
   * BR15 & Tiêu chí nghiệm thu F13:
   * Xác minh danh sách assetId đều tồn tại, thuộc quyền sở hữu của `studentId`
   * và đã ở trạng thái `READY`.
   */
  async verifyAssetsUsableByStudent(
    studentId: string,
    assetIds: readonly string[],
  ): Promise<readonly MediaAsset[]> {
    const uniqueIds = [...new Set(assetIds.map((id) => id.trim()).filter(Boolean))];
    if (uniqueIds.length === 0) {
      return Object.freeze([]);
    }

    const foundAssets = await this.passportRepo.findMediaAssetsByIds(uniqueIds);
    const assetMap = new Map<string, MediaAsset>(foundAssets.map((a) => [a.id, a]));

    for (const id of uniqueIds) {
      const asset = assetMap.get(id);
      if (!asset) {
        throw DomainException.conflict(
          ErrorCode.ASSET_NOT_AVAILABLE,
          `Tệp minh chứng (${id}) không tồn tại hoặc chưa được tải lên hệ thống`,
        );
      }
      asset.assertUsableBy(studentId);
    }

    return Object.freeze(
      uniqueIds.map((id) => assetMap.get(id)).filter((a): a is MediaAsset => Boolean(a)),
    );
  }

  private toResponse(asset: MediaAsset) {
    return Object.freeze({
      id: asset.id,
      ownerId: asset.ownerId,
      category: asset.category,
      fileName: asset.fileName,
      mimeType: asset.mimeType,
      sizeBytes: asset.sizeBytes,
      sha256: asset.sha256,
      objectKey: asset.objectKey,
      status: asset.status,
      version: asset.version,
    });
  }
}
