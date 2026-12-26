import { Controller, Get, Post, Patch, Delete, Body, Param, Query, Req, UseGuards } from '@nestjs/common';
import { ApiTags, ApiOperation, ApiResponse, ApiBearerAuth } from '@nestjs/swagger';
import { TeamUseCase } from '../application/use-cases/team.use-case';
import {
  CreateTeamDto,
  CreateTeamDtoSchema,
  UpdateTeamDto,
  UpdateTeamDtoSchema,
  CreateJoinRequestDto,
  CreateJoinRequestDtoSchema,
  ReviewJoinRequestDto,
  ReviewJoinRequestDtoSchema,
  TransferLeaderDto,
  TransferLeaderDtoSchema,
  SubmitTeamConsentDto,
  SubmitTeamConsentDtoSchema,
} from '../application/dtos/collaboration.dto';
import { ZodValidationPipe, JwtAuthGuard, RolesGuard, IdempotencyGuard, Roles, Idempotent, AuthenticatedUser, Public } from '@shared';

@ApiTags('Team & Collaboration (Collaboration Microservice)')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard, RolesGuard, IdempotencyGuard)
@Controller('api/v1/teams')
export class TeamController {
  constructor(private readonly teamUseCase: TeamUseCase) {}

  @Post()
  @Roles('STUDENT')
  @Idempotent()
  @ApiOperation({ summary: 'Tạo đội thi mới cho cuộc thi' })
  @ApiResponse({ status: 201, description: 'Tạo đội thành công' })
  async createTeam(
    @Req() req: { user: AuthenticatedUser },
    @Body(new ZodValidationPipe(CreateTeamDtoSchema)) dto: CreateTeamDto,
  ) {
    return this.teamUseCase.createTeam(req.user.userId, dto);
  }

  @Patch(':id')
  @Roles('STUDENT')
  @Idempotent()
  @ApiOperation({ summary: 'Chỉnh sửa thông tin đội thi (Chỉ dành cho Trưởng đội)' })
  @ApiResponse({ status: 200, description: 'Cập nhật đội thành công' })
  async updateTeam(
    @Req() req: { user: AuthenticatedUser },
    @Param('id') teamId: string,
    @Body(new ZodValidationPipe(UpdateTeamDtoSchema)) dto: UpdateTeamDto,
  ) {
    return this.teamUseCase.updateTeam(teamId, req.user.userId, dto);
  }

  @Get('me')
  @Roles('STUDENT')
  @ApiOperation({ summary: 'Các đội của tôi ở mọi cuộc thi (kèm trạng thái duyệt của cuộc thi)' })
  @ApiResponse({ status: 200, description: 'Danh sách đội' })
  async getMyTeams(@Req() req: { user: AuthenticatedUser }) {
    return this.teamUseCase.getMyTeams(req.user.userId);
  }

  @Public()
  @Get(':id')
  @ApiOperation({ summary: 'Lấy chi tiết đội thi' })
  @ApiResponse({ status: 200, description: 'Chi tiết đội thi' })
  async getTeamById(@Param('id') id: string) {
    return this.teamUseCase.getTeamById(id);
  }

  @Public()
  @Get('competitions/:competitionId')
  @ApiOperation({ summary: 'Lấy danh sách các đội thi của một cuộc thi (hỗ trợ phân trang cursor/limit)' })
  @ApiResponse({ status: 200, description: 'Danh sách đội' })
  async getCompetitionTeams(
    @Param('competitionId') competitionId: string,
    @Query('limit') limit?: string,
    @Query('cursor') cursor?: string,
  ) {
    return this.teamUseCase.getCompetitionTeams(competitionId, {
      limit: limit ? Number(limit) : undefined,
      cursor,
    });
  }

  @Post(':id/join-requests')
  @Roles('STUDENT')
  @Idempotent()
  @ApiOperation({ summary: 'Gửi yêu cầu xin gia nhập đội thi (JoinRequest)' })
  @ApiResponse({ status: 201, description: 'Đã gửi yêu cầu gia nhập' })
  async sendJoinRequest(
    @Req() req: { user: AuthenticatedUser },
    @Param('id') teamId: string,
    @Body(new ZodValidationPipe(CreateJoinRequestDtoSchema)) dto: CreateJoinRequestDto,
  ) {
    return this.teamUseCase.sendJoinRequest(teamId, req.user.userId, dto);
  }

  @Get('join-requests/me')
  @Roles('STUDENT')
  @ApiOperation({ summary: 'Các yêu cầu gia nhập đang chờ duyệt của tôi' })
  @ApiResponse({ status: 200, description: 'Danh sách yêu cầu PENDING' })
  async getMyJoinRequests(@Req() req: { user: AuthenticatedUser }) {
    return this.teamUseCase.getMyPendingJoinRequests(req.user.userId);
  }

  @Get(':id/join-requests')
  @Roles('STUDENT')
  @ApiOperation({ summary: 'Lấy danh sách các yêu cầu gia nhập của đội (Trưởng đội)' })
  @ApiResponse({ status: 200, description: 'Danh sách yêu cầu gia nhập' })
  async getJoinRequests(
    @Req() req: { user: AuthenticatedUser },
    @Param('id') teamId: string,
  ) {
    return this.teamUseCase.getJoinRequests(teamId, req.user.userId);
  }

  @Post(':id/join-requests/:requestId/review')
  @Roles('STUDENT')
  @Idempotent()
  @ApiOperation({ summary: 'Trưởng đội duyệt hoặc từ chối JoinRequest nguyên tử' })
  @ApiResponse({ status: 200, description: 'Xử lý yêu cầu thành công' })
  async reviewJoinRequest(
    @Req() req: { user: AuthenticatedUser },
    @Param('id') teamId: string,
    @Param('requestId') requestId: string,
    @Body(new ZodValidationPipe(ReviewJoinRequestDtoSchema)) dto: ReviewJoinRequestDto,
  ) {
    return this.teamUseCase.reviewJoinRequest(teamId, requestId, req.user.userId, dto);
  }

  @Post('join-requests/:requestId/withdraw')
  @Roles('STUDENT')
  @ApiOperation({ summary: 'Ứng viên rút yêu cầu gia nhập đã gửi' })
  @ApiResponse({ status: 200, description: 'Đã rút yêu cầu' })
  async withdrawJoinRequest(
    @Req() req: { user: AuthenticatedUser },
    @Param('requestId') requestId: string,
  ) {
    return this.teamUseCase.withdrawJoinRequest(requestId, req.user.userId);
  }

  @Post(':id/leave')
  @Roles('STUDENT')
  @ApiOperation({ summary: 'Rời đội thi' })
  @ApiResponse({ status: 200, description: 'Rời đội thành công' })
  async leaveTeam(
    @Req() req: { user: AuthenticatedUser },
    @Param('id') teamId: string,
  ) {
    return this.teamUseCase.leaveTeam(teamId, req.user.userId);
  }

  @Post(':id/transfer-leader')
  @Roles('STUDENT')
  @ApiOperation({ summary: 'Chuyển giao vai trò trưởng đội cho thành viên khác' })
  @ApiResponse({ status: 200, description: 'Chuyển quyền thành công' })
  async transferLeader(
    @Req() req: { user: AuthenticatedUser },
    @Param('id') teamId: string,
    @Body(new ZodValidationPipe(TransferLeaderDtoSchema)) dto: TransferLeaderDto,
  ) {
    return this.teamUseCase.transferLeader(teamId, req.user.userId, dto);
  }

  @Post(':id/reopen')
  @Roles('STUDENT')
  @ApiOperation({ summary: 'Mở lại đội thi từ hồ sơ đã rút (Reopen from Withdrawal)' })
  @ApiResponse({ status: 200, description: 'Đã mở lại đội' })
  async reopenTeam(
    @Req() req: { user: AuthenticatedUser },
    @Param('id') teamId: string,
  ) {
    return this.teamUseCase.reopenTeamFromWithdrawal(teamId, req.user.userId);
  }

  // ==========================================
  // SCHOL-20: ROSTER FREEZE & SUBMISSION RESERVATIONS
  // ==========================================
  @Post(':id/prepare-submission')
  @Roles('STUDENT')
  @Idempotent()
  @ApiOperation({ summary: 'Bắt đầu quy trình nộp hồ sơ đội (Roster Freeze 10 phút & cấp Lease)' })
  @ApiResponse({ status: 201, description: 'Khóa đội và tạo Reservation thành công' })
  async prepareSubmission(
    @Req() req: { user: AuthenticatedUser },
    @Param('id') teamId: string,
  ) {
    return this.teamUseCase.prepareSubmission(teamId, req.user.userId);
  }

  @Post(':id/consents')
  @Roles('STUDENT')
  @ApiOperation({ summary: 'Thành viên gửi Consent xác nhận nộp hồ sơ đội qua teamId' })
  @ApiResponse({ status: 200, description: 'Đã ghi nhận Consent' })
  async submitConsentByTeamId(
    @Req() req: { user: AuthenticatedUser },
    @Param('id') teamId: string,
    @Body(new ZodValidationPipe(SubmitTeamConsentDtoSchema)) dto: SubmitTeamConsentDto,
  ) {
    return this.teamUseCase.submitTeamConsentByTeamId(teamId, req.user.userId, dto);
  }

  @Get(':id/members/:studentId/profile')
  @Roles('STUDENT')
  @ApiOperation({ summary: 'Xem hồ sơ đồng đội: các trường PUBLIC và TEAMMATES (FR-PROF-05)' })
  @ApiResponse({ status: 200, description: 'Hồ sơ đồng đội' })
  async getTeammateProfile(
    @Req() req: { user: AuthenticatedUser },
    @Param('id') teamId: string,
    @Param('studentId') studentId: string,
  ) {
    return this.teamUseCase.getTeammateProfile(teamId, req.user.userId, studentId);
  }

  @Get(':id/submission')
  @Roles('STUDENT')
  @ApiOperation({ summary: 'Xem phiên nộp hồ sơ đội đang mở: ai đã đồng ý, hạn khoá đội (F37)' })
  @ApiResponse({ status: 200, description: 'Trạng thái phiên nộp' })
  async getActiveSubmission(@Req() req: { user: AuthenticatedUser }, @Param('id') teamId: string) {
    return this.teamUseCase.getActiveSubmission(teamId, req.user.userId);
  }

  @Post('submissions/:reservationId/consents')
  @Roles('STUDENT')
  @ApiOperation({ summary: 'Thành viên gửi Consent xác nhận nộp hồ sơ đội với roster hiện tại' })
  @ApiResponse({ status: 200, description: 'Đã ghi nhận Consent' })
  async submitConsent(
    @Req() req: { user: AuthenticatedUser },
    @Param('reservationId') reservationId: string,
    @Body(new ZodValidationPipe(SubmitTeamConsentDtoSchema)) dto: SubmitTeamConsentDto,
  ) {
    return this.teamUseCase.submitTeamConsent(reservationId, req.user.userId, dto);
  }

  // Opportunity confirms over gRPC after it has stored the application; a student calling this
  // would mark a team SUBMITTED without any application.
  @Post('submissions/:reservationId/confirm')
  @Roles('ADMIN')
  @ApiOperation({ summary: 'Xác nhận nộp hồ sơ đội hoàn tất (Opportunity service / Worker)' })
  @ApiResponse({ status: 200, description: 'Hoàn tất nộp hồ sơ đội' })
  async confirmSubmission(@Param('reservationId') reservationId: string) {
    return this.teamUseCase.confirmSubmission(reservationId);
  }

  @Post('submissions/:reservationId/abort')
  @Roles('STUDENT', 'ADMIN')
  @ApiOperation({ summary: 'Hủy phiên nộp hồ sơ đội và giải phóng khóa Roster Freeze' })
  @ApiResponse({ status: 200, description: 'Đã hủy phiên nộp và mở khóa đội' })
  async abortSubmission(
    @Req() req: { user: AuthenticatedUser },
    @Param('reservationId') reservationId: string,
  ) {
    const actorId = req.user.role === 'ADMIN' ? undefined : req.user.userId;
    return this.teamUseCase.abortSubmission(reservationId, undefined, undefined, actorId);
  }

  @Delete(':id')
  @Roles('STUDENT')
  @ApiOperation({ summary: 'Giải tán và xóa đội thi (Chỉ dành cho Trưởng đội)' })
  @ApiResponse({ status: 200, description: 'Đã giải tán và xóa đội thi' })
  async deleteTeam(
    @Req() req: { user: AuthenticatedUser },
    @Param('id') teamId: string,
  ) {
    return this.teamUseCase.deleteTeam(teamId, req.user.userId);
  }
}
