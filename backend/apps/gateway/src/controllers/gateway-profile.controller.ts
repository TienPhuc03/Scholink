import {
  Controller,
  Get,
  Put,
  Post,
  Body,
  Query,
  Req,
  Inject,
  OnModuleInit,
  Param,
  UseGuards,
} from '@nestjs/common';
import { ClientGrpc } from '@nestjs/microservices';
import {
  ApiTags,
  ApiOperation,
  ApiResponse,
  ApiBearerAuth,
  ApiBody,
  ApiQuery,
} from '@nestjs/swagger';
import { firstValueFrom } from 'rxjs';
import {
  ZodValidationPipe,
  JwtAuthGuard,
  RolesGuard,
  Roles,
  AuthenticatedUser,
  UpdatePassportDto,
  UpdatePassportDtoSchema,
  CreateConsentDto,
  CreateConsentDtoSchema,
  CheckReadinessQueryDto,
  CheckReadinessQueryDtoSchema,
  UpdateFieldPrivacyDto,
  UpdateFieldPrivacyDtoSchema,
  ProfileViewQueryDto,
  ProfileViewQueryDtoSchema,
  ProfileSuggestionQueryDto,
  ProfileSuggestionQueryDtoSchema,
  RateLimit,
} from '@shared';
import {
  GATEWAY_IDENTITY_GRPC,
  GATEWAY_OPPORTUNITY_GRPC,
  IdentityGrpcClient,
  OpportunityGrpcClient,
} from '../grpc-clients.interface';

@ApiTags('Profile & Passport (Identity Service)')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard, RolesGuard)
@Controller('api/v1/profiles')
export class GatewayProfileController implements OnModuleInit {
  private identityService!: IdentityGrpcClient;
  private opportunityService!: OpportunityGrpcClient;

  constructor(
    @Inject(GATEWAY_IDENTITY_GRPC) private readonly client: ClientGrpc,
    @Inject(GATEWAY_OPPORTUNITY_GRPC) private readonly opportunityClient: ClientGrpc,
  ) {}

  onModuleInit() {
    this.identityService = this.client.getService<IdentityGrpcClient>('IdentityGrpcService');
    this.opportunityService =
      this.opportunityClient.getService<OpportunityGrpcClient>('OpportunityGrpcService');
  }

  @Get('me')
  @Roles('STUDENT')
  @ApiOperation({ summary: 'Lấy Passport của sinh viên đang đăng nhập (owner lấy từ token)' })
  @ApiResponse({ status: 200, description: 'Thông tin Passport' })
  async getMyPassport(@Req() req: { user: AuthenticatedUser }) {
    return firstValueFrom(
      this.identityService.getMyPassport({ studentId: req.user.userId }),
    );
  }

  @Put('me/privacy')
  @Roles('STUDENT')
  @ApiOperation({
    summary: 'Chọn quyền hiển thị PRIVATE / TEAMMATES / PUBLIC cho từng trường Passport (FR-PROF-05)',
  })
  @ApiBody({
    schema: {
      type: 'object',
      properties: {
        fieldPrivacy: {
          type: 'object',
          additionalProperties: { type: 'string', enum: ['PRIVATE', 'TEAMMATES', 'PUBLIC'] },
          example: { email: 'PRIVATE', phone: 'TEAMMATES', education: 'PUBLIC' },
        },
      },
    },
  })
  @ApiResponse({ status: 200, description: 'Passport kèm quyền hiển thị mới (không đổi phiên bản hồ sơ)' })
  async updateFieldPrivacy(
    @Req() req: { user: AuthenticatedUser },
    @Body(new ZodValidationPipe(UpdateFieldPrivacyDtoSchema)) dto: UpdateFieldPrivacyDto,
  ) {
    return firstValueFrom(
      this.identityService.updateFieldPrivacy({ studentId: req.user.userId, fieldPrivacy: dto.fieldPrivacy }),
    );
  }

  @Get('me/view')
  @Roles('STUDENT')
  @ApiOperation({ summary: 'Xem thử Passport của mình như người khác thấy (FR-PROF-05)' })
  @ApiQuery({ name: 'audience', required: false, enum: ['PUBLIC', 'TEAMMATES'] })
  @ApiResponse({ status: 200, description: 'Các trường được hiển thị cho đối tượng đã chọn' })
  async previewMyProfile(
    @Req() req: { user: AuthenticatedUser },
    @Query(new ZodValidationPipe(ProfileViewQueryDtoSchema)) query: ProfileViewQueryDto,
  ) {
    return firstValueFrom(
      this.identityService.getProfileView({ studentId: req.user.userId, audience: query.audience }),
    );
  }

  @Get('me/readiness')
  @Roles('STUDENT')
  @ApiOperation({
    summary: 'Kiểm tra độ sẵn sàng hồ sơ và dự báo kết quả sàng lọc theo Cơ hội (FR-PROF-03 / FR-PROF-08)',
  })
  @ApiQuery({
    name: 'opportunityId',
    required: true,
    type: String,
    example: 'opp_vinai_scholarship_2026',
  })
  @ApiResponse({
    status: 200,
    description: 'Điểm sẵn sàng (readinessScore), trường còn thiếu và kết quả sàng lọc dự kiến',
  })
  async checkReadiness(
    @Req() req: { user: AuthenticatedUser },
    @Query(new ZodValidationPipe(CheckReadinessQueryDtoSchema)) query: CheckReadinessQueryDto,
  ) {
    return firstValueFrom(
      this.opportunityService.checkReadiness({
        studentId: req.user.userId,
        opportunityId: query.opportunityId,
      }),
    );
  }

  @Put('me')
  @Roles('STUDENT')
  @ApiOperation({ summary: 'Cập nhật Passport bất biến và tính lại điểm hoàn thiện 7 thành phần' })
  @ApiBody({
    schema: {
      type: 'object',
      properties: {
        expectedVersion: {
          type: 'number',
          description: 'Phiên bản Passport hiện tại để kiểm tra Optimistic Concurrency (tùy chọn)',
          example: 1,
        },
        fullName: { type: 'string', example: 'Nguyễn Văn Sinh Viên' },
        bio: { type: 'string', example: 'Sinh viên đam mê AI và Công nghệ phần mềm' },
        regionCode: { type: 'string', example: 'VN-SG' },
        avatarAssetId: { type: 'string', example: 'asset_avatar_001' },
        education: {
          type: 'object',
          properties: {
            institution: { type: 'string', example: 'Đại học Bách Khoa TP.HCM' },
            major: { type: 'string', example: 'Khoa học Máy tính' },
            startYear: { type: 'number', example: 2023 },
            gpa: { type: 'number', example: 3.82 },
            gpaScale: { type: 'number', example: 4 },
          },
        },
        skills: { type: 'array', items: { type: 'string' }, example: ['Python', 'TypeScript', 'NestJS'] },
        certificates: {
          type: 'array',
          items: { type: 'object' },
          example: [
            {
              type: 'LANGUAGE',
              name: 'IELTS Academic',
              score: '7.5',
              issuedDate: '2025-01-15T00:00:00.000Z',
            },
          ],
        },
        achievements: { type: 'array', items: { type: 'string' }, example: ['Học bổng Khuyến khích Học tập'] },
        cvAssetId: { type: 'string', example: 'asset_cv_nguyen_van_sinh_vien.pdf' },
        isLookingForTeammate: { type: 'boolean', example: true },
        isOpenForScholarship: { type: 'boolean', example: true },
        isOpenForMentoring: { type: 'boolean', example: false },
      },
    },
  })
  @ApiResponse({ status: 200, description: 'Cập nhật Passport thành công' })
  async updateMyPassport(
    @Req() req: { user: AuthenticatedUser },
    @Body(new ZodValidationPipe(UpdatePassportDtoSchema)) dto: UpdatePassportDto,
  ) {
    const clearFields = (['skills', 'achievements', 'certificates'] as const).filter(
      (field) => dto[field]?.length === 0,
    );
    return firstValueFrom(
      this.identityService.updateMyPassport({
        ...dto,
        studentId: req.user.userId,
        clearFields,
      }),
    );
  }

  @Post('me/consents')
  @Roles('STUDENT')
  @ApiOperation({ summary: 'Tạo Consent xác nhận chia sẻ Snapshot bất biến cho cơ hội' })
  @ApiBody({
    schema: {
      type: 'object',
      properties: {
        opportunityId: { type: 'string', example: 'opp_vinai_scholarship_2026' },
        submissionId: { type: 'string', example: 'sub_test_001' },
        previewId: { type: 'string', example: 'prv_replace_with_actual_preview_id' },
        snapshotId: { type: 'string', example: 'snap_replace_with_actual_snapshot_id' },
        profileVersion: { type: 'number', example: 2 },
        ruleVersion: { type: 'number', example: 1 },
        manifestHash: { type: 'string', example: 'hash_from_preview' },
        payloadHash: { type: 'string', example: 'hash_from_preview' },
        scope: {
          type: 'array',
          items: { type: 'string', enum: ['SNAPSHOT', 'ATTACHMENTS'] },
          example: ['SNAPSHOT', 'ATTACHMENTS'],
        },
      },
      required: [
        'opportunityId',
        'submissionId',
        'previewId',
        'snapshotId',
        'profileVersion',
        'ruleVersion',
        'manifestHash',
        'payloadHash',
      ],
    },
  })
  @ApiResponse({ status: 201, description: 'Tạo Consent thành công' })
  async createConsent(
    @Req() req: { user: AuthenticatedUser },
    @Body(new ZodValidationPipe(CreateConsentDtoSchema)) dto: CreateConsentDto,
  ) {
    return firstValueFrom(
      this.identityService.createConsent({
        ...dto,
        studentId: req.user.userId,
      }),
    );
  }

  @Get('me/cv-skills')
  @Roles('STUDENT')
  // OCR of a scanned CV takes seconds of CPU.
  @RateLimit({ limit: 5, windowSeconds: 60 })
  @ApiOperation({ summary: 'Đọc CV trong Passport (chữ trong PDF hoặc OCR bản scan) để gợi ý kỹ năng' })
  @ApiResponse({ status: 200, description: '{ skills: string[], source: TEXT | OCR, cvFileName }' })
  async suggestSkillsFromCv(@Req() req: { user: AuthenticatedUser }) {
    const res = await firstValueFrom(this.identityService.suggestSkillsFromCv({ studentId: req.user.userId }));
    // gRPC leaves out an empty list.
    return { skills: res.skills ?? [], source: res.source || 'TEXT', cvFileName: res.cvFileName ?? '' };
  }

  @Get('suggestions')
  @Roles('STUDENT')
  @ApiOperation({ summary: 'Gợi ý khu vực, trường, chuyên ngành khi nhập Passport (autocomplete)' })
  @ApiQuery({ name: 'field', required: true, enum: ['region', 'institution', 'major'] })
  @ApiQuery({ name: 'q', required: false })
  @ApiQuery({ name: 'institution', required: false, description: 'Trường đã chọn, để ưu tiên ngành của trường' })
  @ApiResponse({ status: 200, description: '{ suggestions: [{ value, detail }] }' })
  async suggestProfileValues(
    @Query(new ZodValidationPipe(ProfileSuggestionQueryDtoSchema)) query: ProfileSuggestionQueryDto,
  ) {
    const res = await firstValueFrom(
      this.identityService.suggestProfileValues({
        field: query.field,
        query: query.q,
        institution: query.institution,
        limit: query.limit,
      }),
    );
    // gRPC leaves out an empty list.
    return { suggestions: res.suggestions ?? [] };
  }

  /** FR-PROF-05: public view of another student's Passport. Declared last so `me/...` routes win. */
  @Get(':studentId')
  @Roles('STUDENT', 'ORGANIZER', 'ADMIN')
  @ApiOperation({ summary: 'Xem hồ sơ công khai của một sinh viên: chỉ các trường đặt PUBLIC (FR-PROF-05)' })
  @ApiResponse({ status: 200, description: 'Hồ sơ công khai' })
  async getPublicProfile(@Param('studentId') studentId: string) {
    return firstValueFrom(this.identityService.getProfileView({ studentId, audience: 'PUBLIC' }));
  }
}
