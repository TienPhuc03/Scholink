import { Controller, UseFilters } from '@nestjs/common';
import { GrpcMethod } from '@nestjs/microservices';
import { PassportUseCase } from '../application/use-cases/passport.use-case';
import { MediaUseCase } from '../application/use-cases/media.use-case';
import {
  UpdatePassportDto,
  CreateConsentDto,
  CreateUploadUrlDto,
  CompleteUploadDto,
} from '../application/dtos/passport.dto';
import { GrpcExceptionFilter } from '@shared';
import { SuggestionField, suggestProfileValues } from '../domain/profile-suggestions';

const CLEARABLE_LIST_FIELDS = ['skills', 'achievements', 'certificates'] as const;

@UseFilters(GrpcExceptionFilter)
@Controller()
export class ProfileController {
  constructor(
    private readonly passportUseCase: PassportUseCase,
    private readonly mediaUseCase: MediaUseCase,
  ) {}

  @GrpcMethod('IdentityGrpcService', 'GetMyPassport')
  async getMyPassport(data: { studentId: string }) {
    return this.passportUseCase.getMyPassport(data.studentId);
  }

  @GrpcMethod('IdentityGrpcService', 'UpdateMyPassport')
  async updateMyPassport(data: UpdatePassportDto & { studentId: string; clearFields?: string[] }) {
    const { studentId, clearFields, ...dto } = data;
    // gRPC drops empty lists, so the gateway names the ones the client emptied.
    for (const field of CLEARABLE_LIST_FIELDS) {
      if (clearFields?.includes(field)) dto[field] = [];
    }
    return this.passportUseCase.updateMyPassport(studentId, dto);
  }

  @GrpcMethod('IdentityGrpcService', 'UpdateFieldPrivacy')
  async updateFieldPrivacy(data: { studentId: string; fieldPrivacy?: Record<string, string> }) {
    return this.passportUseCase.updateFieldPrivacy(data.studentId, data.fieldPrivacy ?? {});
  }

  @GrpcMethod('IdentityGrpcService', 'GetProfileView')
  async getProfileView(data: { studentId: string; audience: string }) {
    return this.passportUseCase.getProfileView(data.studentId, data.audience as 'PUBLIC' | 'TEAMMATES');
  }

  @GrpcMethod('IdentityGrpcService', 'GetProfileViews')
  async getProfileViews(data: { studentIds?: string[]; audience: string }) {
    const profiles = await this.passportUseCase.getProfileViews(
      data.studentIds ?? [],
      (data.audience || 'TEAMMATES') as 'PUBLIC' | 'TEAMMATES',
    );
    return { profiles };
  }

  @GrpcMethod('IdentityGrpcService', 'SuggestProfileValues')
  suggestProfileValues(data: { field: SuggestionField; query?: string; institution?: string; limit?: number }) {
    return {
      suggestions: suggestProfileValues(data.field, data.query ?? '', {
        institution: data.institution,
        limit: data.limit || undefined,
      }),
    };
  }

  @GrpcMethod('IdentityGrpcService', 'SuggestSkillsFromCv')
  async suggestSkillsFromCv(data: { studentId: string }) {
    return this.mediaUseCase.suggestSkillsFromCv(data.studentId);
  }

  @GrpcMethod('IdentityGrpcService', 'CreateConsent')
  async createConsent(data: CreateConsentDto & { studentId: string }) {
    const { studentId, ...dto } = data;
    return this.passportUseCase.createConsent(studentId, dto);
  }

  @GrpcMethod('IdentityGrpcService', 'CreateUploadUrl')
  async createUploadUrl(data: CreateUploadUrlDto & { ownerId: string }) {
    const { ownerId, ...dto } = data;
    return this.mediaUseCase.createUploadUrl(ownerId, dto);
  }

  @GrpcMethod('IdentityGrpcService', 'CompleteUpload')
  async completeUpload(
    data: CompleteUploadDto & { ownerId: string; assetId: string },
  ) {
    const { ownerId, assetId, ...dto } = data;
    return this.mediaUseCase.completeUpload(ownerId, assetId, dto);
  }

  @GrpcMethod('IdentityGrpcService', 'GetMediaAsset')
  async getMediaAsset(data: { ownerId: string; assetId: string }) {
    return this.mediaUseCase.getMediaAsset(data.ownerId, data.assetId);
  }

  @GrpcMethod('IdentityGrpcService', 'GetProfileSnapshot')
  async getProfileSnapshot(data: { studentId: string; attachmentIds?: string[] }) {
    return this.passportUseCase.getProfileSnapshot(data.studentId, data.attachmentIds ?? []);
  }

  @GrpcMethod('IdentityGrpcService', 'ValidateConsent')
  async validateConsent(data: {
    studentId: string;
    consentId: string;
    previewId: string;
    snapshotId: string;
    opportunityId: string;
    expectedRuleVersion: number;
    expectedPayloadHash: string;
    attachmentIds?: string[];
    requiredScope?: string[];
  }) {
    return this.passportUseCase.validateConsent(data);
  }
}
