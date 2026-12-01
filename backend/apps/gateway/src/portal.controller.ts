import { Controller, Get, NotFoundException, Res } from '@nestjs/common';
import { ApiTags, ApiOperation } from '@nestjs/swagger';
import { Response } from 'express';

@ApiTags('Gateway Web Portal')
@Controller()
export class PortalController {
  @Get('portal')
  @ApiOperation({ summary: 'Giao diện Web Admin & Organizer Kanban (TV3 Backend)' })
  getPortal(@Res() res: Response) {
    this.requireDevelopmentPortal();
    res.setHeader('Content-Type', 'text/html; charset=utf-8');
    res.send(this.renderHtml());
  }

  @Get('admin')
  getAdmin(@Res() res: Response) {
    this.requireDevelopmentPortal();
    res.redirect('/portal#admin');
  }

  @Get('organizer')
  getOrganizer(@Res() res: Response) {
    this.requireDevelopmentPortal();
    res.redirect('/portal#kanban');
  }

  private requireDevelopmentPortal(): void {
    if (process.env.NODE_ENV === 'production') throw new NotFoundException();
  }

  private renderHtml(): string {
    return `<!DOCTYPE html>
<html lang="vi">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>Scholink — Admin & Organizer Portal</title>
  <link rel="preconnect" href="https://fonts.googleapis.com">
  <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
  <link href="https://fonts.googleapis.com/css2?family=Plus+Jakarta+Sans:wght@400;500;600;700;800&family=JetBrains+Mono:wght@400;500;600&display=swap" rel="stylesheet">
  <style>
    :root {
      --bg: #0b0f19;
      --card-bg: rgba(18, 24, 40, 0.75);
      --card-border: rgba(255, 255, 255, 0.08);
      --primary: #3b82f6;
      --primary-hover: #2563eb;
      --primary-glow: rgba(59, 130, 246, 0.35);
      --accent: #8b5cf6;
      --success: #10b981;
      --warning: #f59e0b;
      --danger: #ef4444;
      --text: #f3f4f6;
      --text-muted: #9ca3af;
      --font: 'Plus Jakarta Sans', sans-serif;
      --mono: 'JetBrains Mono', monospace;
    }
    * { box-sizing: border-box; margin: 0; padding: 0; }
    body {
      background-color: var(--bg);
      background-image: 
        radial-gradient(at 0% 0%, rgba(59, 130, 246, 0.12) 0px, transparent 50%),
        radial-gradient(at 100% 100%, rgba(139, 92, 246, 0.12) 0px, transparent 50%);
      color: var(--text);
      font-family: var(--font);
      min-height: 100vh;
      display: flex;
      flex-direction: column;
    }
    header {
      background: rgba(15, 23, 42, 0.85);
      backdrop-filter: blur(16px);
      border-bottom: 1px solid var(--card-border);
      padding: 1rem 2rem;
      display: flex;
      justify-content: space-between;
      align-items: center;
      position: sticky;
      top: 0;
      z-index: 50;
    }
    .logo {
      display: flex;
      align-items: center;
      gap: 0.75rem;
      font-size: 1.35rem;
      font-weight: 800;
      letter-spacing: -0.02em;
      background: linear-gradient(135deg, #60a5fa, #c084fc);
      -webkit-background-clip: text;
      -webkit-text-fill-color: transparent;
    }
    .badge {
      font-size: 0.7rem;
      padding: 0.2rem 0.5rem;
      border-radius: 999px;
      font-weight: 700;
      text-transform: uppercase;
      letter-spacing: 0.05em;
    }
    .badge-blue { background: rgba(59, 130, 246, 0.2); color: #60a5fa; border: 1px solid rgba(59, 130, 246, 0.4); }
    .badge-green { background: rgba(16, 185, 129, 0.2); color: #34d399; border: 1px solid rgba(16, 185, 129, 0.4); }
    .badge-purple { background: rgba(139, 92, 246, 0.2); color: #a78bfa; border: 1px solid rgba(139, 92, 246, 0.4); }
    
    nav {
      display: flex;
      gap: 0.5rem;
    }
    .nav-btn {
      background: transparent;
      border: 1px solid transparent;
      color: var(--text-muted);
      padding: 0.55rem 1.1rem;
      border-radius: 8px;
      font-family: var(--font);
      font-size: 0.875rem;
      font-weight: 600;
      cursor: pointer;
      transition: all 0.2s ease;
      display: flex;
      align-items: center;
      gap: 0.5rem;
    }
    .nav-btn:hover {
      color: var(--text);
      background: rgba(255, 255, 255, 0.05);
    }
    .nav-btn.active {
      color: #fff;
      background: rgba(59, 130, 246, 0.2);
      border-color: rgba(59, 130, 246, 0.5);
      box-shadow: 0 0 12px var(--primary-glow);
    }

    main {
      flex: 1;
      padding: 2rem;
      max-width: 1440px;
      margin: 0 auto;
      width: 100%;
    }
    .tab-content { display: none; }
    .tab-content.active { display: block; animation: fadeIn 0.3s ease; }
    @keyframes fadeIn { from { opacity: 0; transform: translateY(6px); } to { opacity: 1; transform: translateY(0); } }

    .card {
      background: var(--card-bg);
      backdrop-filter: blur(12px);
      border: 1px solid var(--card-border);
      border-radius: 14px;
      padding: 1.5rem;
      box-shadow: 0 8px 32px rgba(0, 0, 0, 0.3);
      margin-bottom: 1.5rem;
    }
    .card-header {
      display: flex;
      justify-content: space-between;
      align-items: center;
      margin-bottom: 1.25rem;
      padding-bottom: 0.75rem;
      border-bottom: 1px solid var(--card-border);
    }
    .card-title {
      font-size: 1.15rem;
      font-weight: 700;
      display: flex;
      align-items: center;
      gap: 0.5rem;
    }
    .card-desc {
      color: var(--text-muted);
      font-size: 0.85rem;
      margin-top: 0.25rem;
    }

    .grid-2 { display: grid; grid-template-columns: 1fr 1fr; gap: 1.5rem; }
    .grid-3 { display: grid; grid-template-columns: repeat(3, 1fr); gap: 1.5rem; }
    @media (max-width: 900px) { .grid-2, .grid-3 { grid-template-columns: 1fr; } }

    /* Form controls */
    .form-group {
      margin-bottom: 1rem;
    }
    label {
      display: block;
      font-size: 0.825rem;
      font-weight: 600;
      color: var(--text-muted);
      margin-bottom: 0.35rem;
    }
    input, select, textarea {
      width: 100%;
      background: rgba(15, 23, 42, 0.6);
      border: 1px solid rgba(255, 255, 255, 0.12);
      border-radius: 8px;
      padding: 0.65rem 0.9rem;
      color: var(--text);
      font-family: var(--font);
      font-size: 0.9rem;
      outline: none;
      transition: border-color 0.2s;
    }
    input:focus, select:focus, textarea:focus {
      border-color: var(--primary);
      box-shadow: 0 0 0 2px var(--primary-glow);
    }
    .btn {
      background: var(--primary);
      color: #fff;
      border: none;
      padding: 0.65rem 1.25rem;
      border-radius: 8px;
      font-family: var(--font);
      font-size: 0.875rem;
      font-weight: 600;
      cursor: pointer;
      display: inline-flex;
      align-items: center;
      gap: 0.5rem;
      transition: all 0.2s;
    }
    .btn:hover { background: var(--primary-hover); transform: translateY(-1px); }
    .btn-success { background: var(--success); }
    .btn-success:hover { background: #059669; }
    .btn-danger { background: var(--danger); }
    .btn-danger:hover { background: #dc2626; }
    .btn-secondary { background: rgba(255, 255, 255, 0.1); border: 1px solid var(--card-border); }
    .btn-secondary:hover { background: rgba(255, 255, 255, 0.15); }
    .btn-sm { padding: 0.35rem 0.65rem; font-size: 0.775rem; }

    /* Kanban Board */
    .kanban-board {
      display: grid;
      grid-template-columns: repeat(6, 1fr);
      gap: 1rem;
      overflow-x: auto;
      padding-bottom: 1rem;
      min-height: 520px;
    }
    @media (max-width: 1200px) {
      .kanban-board { min-width: 1200px; }
    }
    .kanban-col {
      background: rgba(15, 23, 42, 0.45);
      border: 1px solid var(--card-border);
      border-radius: 10px;
      display: flex;
      flex-direction: column;
    }
    .kanban-col-header {
      padding: 0.85rem;
      border-bottom: 1px solid var(--card-border);
      font-weight: 700;
      font-size: 0.85rem;
      display: flex;
      justify-content: space-between;
      align-items: center;
      text-transform: uppercase;
      letter-spacing: 0.04em;
    }
    .kanban-col-count {
      background: rgba(255, 255, 255, 0.1);
      padding: 0.15rem 0.5rem;
      border-radius: 999px;
      font-size: 0.75rem;
    }
    .kanban-cards {
      padding: 0.75rem;
      flex: 1;
      display: flex;
      flex-direction: column;
      gap: 0.75rem;
    }
    .kanban-card {
      background: rgba(30, 41, 59, 0.8);
      border: 1px solid rgba(255, 255, 255, 0.08);
      border-radius: 8px;
      padding: 0.85rem;
      box-shadow: 0 4px 12px rgba(0, 0, 0, 0.2);
      transition: all 0.2s;
    }
    .kanban-card:hover {
      border-color: rgba(59, 130, 246, 0.5);
      transform: translateY(-2px);
    }
    .card-meta {
      font-size: 0.75rem;
      color: var(--text-muted);
      margin-top: 0.4rem;
      font-family: var(--mono);
    }
    .card-actions {
      margin-top: 0.65rem;
      display: flex;
      gap: 0.35rem;
      flex-wrap: wrap;
    }

    /* Table styles */
    table {
      width: 100%;
      border-collapse: collapse;
      font-size: 0.875rem;
    }
    th {
      text-align: left;
      padding: 0.75rem 1rem;
      background: rgba(15, 23, 42, 0.6);
      color: var(--text-muted);
      font-weight: 600;
      border-bottom: 1px solid var(--card-border);
    }
    td {
      padding: 0.75rem 1rem;
      border-bottom: 1px solid rgba(255, 255, 255, 0.04);
    }
    tr:hover td {
      background: rgba(255, 255, 255, 0.02);
    }

    /* Chat UI */
    .chat-layout {
      display: grid;
      grid-template-columns: 280px 1fr;
      gap: 1.25rem;
      height: 560px;
    }
    .chat-rooms {
      border-right: 1px solid var(--card-border);
      padding-right: 1rem;
      overflow-y: auto;
    }
    .room-item {
      padding: 0.75rem;
      border-radius: 8px;
      cursor: pointer;
      margin-bottom: 0.4rem;
      border: 1px solid transparent;
      transition: all 0.2s;
    }
    .room-item:hover { background: rgba(255, 255, 255, 0.05); }
    .room-item.active { background: rgba(59, 130, 246, 0.2); border-color: rgba(59, 130, 246, 0.4); }
    .chat-messages {
      display: flex;
      flex-direction: column;
      height: 100%;
    }
    .message-stream {
      flex: 1;
      overflow-y: auto;
      padding: 1rem;
      display: flex;
      flex-direction: column;
      gap: 0.75rem;
      background: rgba(15, 23, 42, 0.3);
      border-radius: 8px;
    }
    .chat-bubble {
      max-width: 75%;
      padding: 0.65rem 0.9rem;
      border-radius: 12px;
      font-size: 0.875rem;
      line-height: 1.4;
    }
    .bubble-in {
      align-self: flex-start;
      background: rgba(30, 41, 59, 0.9);
      border: 1px solid rgba(255, 255, 255, 0.08);
    }
    .bubble-out {
      align-self: flex-end;
      background: var(--primary);
      color: #fff;
    }
    .bubble-seq {
      font-size: 0.65rem;
      opacity: 0.7;
      font-family: var(--mono);
      margin-bottom: 0.2rem;
    }

    /* Logs & health */
    .health-pill {
      display: inline-flex;
      align-items: center;
      gap: 0.4rem;
      padding: 0.35rem 0.75rem;
      border-radius: 999px;
      font-size: 0.8rem;
      font-weight: 600;
      background: rgba(16, 185, 129, 0.15);
      color: #10b981;
      border: 1px solid rgba(16, 185, 129, 0.3);
    }
    .status-dot {
      width: 8px;
      height: 8px;
      border-radius: 50%;
      background: currentColor;
    }
    .console-box {
      background: #050811;
      border: 1px solid rgba(255, 255, 255, 0.08);
      border-radius: 8px;
      padding: 1rem;
      font-family: var(--mono);
      font-size: 0.8rem;
      color: #38bdf8;
      max-height: 180px;
      overflow-y: auto;
      white-space: pre-wrap;
    }
  </style>
</head>
<body>

  <header>
    <div class="logo">
      <span>SCHOLINK</span>
      <span class="badge badge-purple">TV3 Backend Portal</span>
    </div>
    <nav>
      <button class="nav-btn active" onclick="switchTab('admin', this)">🏢 Admin Tổ Chức</button>
      <button class="nav-btn" onclick="switchTab('kanban', this)">📋 Kanban Organizer</button>
      <button class="nav-btn" onclick="switchTab('teams', this)">🤝 Đội Thi & Roster Freeze</button>
      <button class="nav-btn" onclick="switchTab('chat', this)">💬 Chat Monotonic Seq</button>
      <button class="nav-btn" onclick="switchTab('crawler', this)">🕷️ Crawler & Cảnh Báo (CRAWL-08)</button>
      <button class="nav-btn" onclick="switchTab('analytics', this)">📊 Thống Kê BO & Demo (ADM-03)</button>
      <button class="nav-btn" onclick="switchTab('otp', this)">📧 Email OTP (SMTP)</button>
      <button class="nav-btn" onclick="switchTab('wallet', this)">💳 Ví &amp; PayOS</button>
      <button class="nav-btn" onclick="switchTab('health', this)">🩺 Health & Topology</button>
    </nav>
  </header>

  <main>

    <!-- TAB 1: ADMIN ORGANIZATIONS (F15) -->
    <div id="tab-admin" class="tab-content active">
      <div class="card">
        <div class="card-header">
          <div>
            <h2 class="card-title">🏢 Quản Trị Đơn Vị & Cấp Quyền Organizer (F15)</h2>
            <p class="card-desc">Tạo tổ chức cấp học bổng / ban tổ chức cuộc thi và phân quyền tài khoản Organizer.</p>
          </div>
          <button class="btn btn-secondary btn-sm" onclick="loadOrganizations()">🔄 Tải lại</button>
        </div>

        <div class="grid-2">
          <div>
            <h3 style="font-size: 1rem; margin-bottom: 0.75rem;">➕ Tạo Đơn Vị Tổ Chức Mới</h3>
            <div class="form-group">
              <label>Tên Đơn Vị / Doanh Nghiệp *</label>
              <input type="text" id="orgName" placeholder="Ví dụ: Quỹ Đổi Mới Sáng Tạo VinAI Lab">
            </div>
            <div class="form-group">
              <label>Mã số thuế / Giấy phép</label>
              <input type="text" id="orgTax" placeholder="0101234567">
            </div>
            <div class="form-group">
              <label>Email Liên Hệ</label>
              <input type="email" id="orgEmail" placeholder="contact@vinai.io">
            </div>
            <div class="form-group">
              <label>Mô tả ngắn</label>
              <textarea id="orgDesc" rows="2" placeholder="Tổ chức tài trợ học bổng nghiên cứu trí tuệ nhân tạo"></textarea>
            </div>
            <button class="btn" onclick="createOrganization()">Tạo Tổ Chức</button>
          </div>

          <div>
            <h3 style="font-size: 1rem; margin-bottom: 0.75rem;">🔑 Cấp Quyền Organizer Cho Người Dùng</h3>
            <div class="form-group">
              <label>Chọn Tổ Chức *</label>
              <select id="assignOrgSelect">
                <option value="">-- Đang tải danh sách tổ chức... --</option>
              </select>
            </div>
            <div class="form-group">
              <label>Email Người Dùng Cần Cấp Quyền *</label>
              <input type="email" id="assignUserEmail" placeholder="organizer@scholink.edu.vn">
            </div>
            <div class="form-group">
              <label>Vai trò trong tổ chức</label>
              <select id="assignRoleSelect">
                <option value="ORGANIZER_ADMIN">Quản Trị Viên (ORGANIZER_ADMIN)</option>
                <option value="ORGANIZER_MEMBER">Thành Viên Tuyển Chọn (ORGANIZER_MEMBER)</option>
              </select>
            </div>
            <button class="btn btn-success" onclick="assignOrganizer()">Cấp Quyền Organizer</button>
          </div>
        </div>
      </div>

      <div class="card">
        <h3 class="card-title" style="margin-bottom: 1rem;">Danh Sách Tổ Chức Đã Đăng Ký</h3>
        <table>
          <thead>
            <tr>
              <th>Mã ID</th>
              <th>Tên Đơn Vị</th>
              <th>Email</th>
              <th>Mã Thuế</th>
              <th>Trạng Thái</th>
            </tr>
          </thead>
          <tbody id="orgListBody">
            <tr><td colspan="5" style="text-align: center; color: var(--text-muted);">Đang tải dữ liệu...</td></tr>
          </tbody>
        </table>
      </div>
    </div>

    <!-- TAB 2: ORGANIZER KANBAN (F24) -->
    <div id="tab-kanban" class="tab-content">
      <div class="card">
        <div class="card-header">
          <div>
            <h2 class="card-title">📋 Bảng Kanban Thẩm Định Hồ Sơ Ứng Tuyển (F24)</h2>
            <p class="card-desc">Organizer theo dõi và chuyển trạng thái hồ sơ ứng viên theo quy chuẩn SRS v3.2.</p>
          </div>
          <div style="display: flex; gap: 0.5rem; align-items: center;">
            <select id="kanbanOpportunitySelect" style="width: 320px;" onchange="loadKanban()">
              <option value="opp_vinai_scholarship_2026">Học bổng Nghiên cứu VinAI 2026</option>
              <option value="opp_fpt_tech_scholarship_2026">Học bổng Nữ sinh FPT 2026</option>
              <option value="opp_scholink_ai_challenge_2026">Cuộc thi Scholink AI Challenge 2026</option>
            </select>
            <button class="btn btn-secondary btn-sm" onclick="loadKanban()">🔄 Tải lại</button>
          </div>
        </div>

        <div class="kanban-board">
          <div class="kanban-col">
            <div class="kanban-col-header" style="color: #60a5fa;">Mới nộp <span class="kanban-col-count" id="count-APPLIED">0</span></div>
            <div class="kanban-cards" id="col-APPLIED"></div>
          </div>
          <div class="kanban-col">
            <div class="kanban-col-header" style="color: #38bdf8;">Đang Thẩm Định <span class="kanban-col-count" id="count-REVIEWING">0</span></div>
            <div class="kanban-cards" id="col-REVIEWING"></div>
          </div>
          <div class="kanban-col">
            <div class="kanban-col-header" style="color: #c084fc;">Vòng Trong <span class="kanban-col-count" id="count-SHORTLISTED">0</span></div>
            <div class="kanban-cards" id="col-SHORTLISTED"></div>
          </div>
          <div class="kanban-col">
            <div class="kanban-col-header" style="color: #fbbf24;">Phỏng Vấn <span class="kanban-col-count" id="count-INTERVIEW">0</span></div>
            <div class="kanban-cards" id="col-INTERVIEW"></div>
          </div>
          <div class="kanban-col">
            <div class="kanban-col-header" style="color: #34d399;">Trúng Tuyển <span class="kanban-col-count" id="count-ACCEPTED">0</span></div>
            <div class="kanban-cards" id="col-ACCEPTED"></div>
          </div>
          <div class="kanban-col">
            <div class="kanban-col-header" style="color: #f87171;">Từ Chối <span class="kanban-col-count" id="count-REJECTED">0</span></div>
            <div class="kanban-cards" id="col-REJECTED"></div>
          </div>
        </div>
      </div>
    </div>

    <!-- TAB 3: TEAMS, RECRUITMENT & ROSTER FREEZE (SCHOL-32 & SCHOL-33) -->
    <div id="tab-teams" class="tab-content">
      <!-- Persona Switcher -->
      <div class="card" style="background: rgba(30, 41, 59, 0.7); border-color: rgba(96, 165, 250, 0.3);">
        <div style="display: flex; justify-content: space-between; align-items: center; flex-wrap: wrap; gap: 1rem;">
          <div>
            <div style="font-size: 0.8rem; text-transform: uppercase; letter-spacing: 0.05em; color: var(--text-muted); font-weight: 700;">
              👤 Chuyển Đổi Tài Khoản Kiểm Thử (Demo 3 Tài Khoản SCHOL-33)
            </div>
            <div style="margin-top: 0.3rem; font-size: 0.95rem; font-weight: 600;">
              Đang thao tác với tư cách: <span id="currentPersonaBadge" class="badge badge-blue">Đang tải...</span>
              <span id="currentPersonaEmail" style="color: var(--text-muted); font-family: var(--mono); font-size: 0.8rem; margin-left: 0.5rem;"></span>
            </div>
          </div>
          <div style="display: flex; gap: 0.5rem; flex-wrap: wrap;">
            <button class="btn btn-sm btn-secondary" id="btnPersona1" onclick="switchPersona('student@scholink.edu.vn', 'Student@2026', 'Trưởng Đội BK AI (usr_student_001)', this)">
              👑 Trưởng Đội (Student 1)
            </button>
            <button class="btn btn-sm btn-secondary" id="btnPersona2" onclick="switchPersona('applicant1@scholink.edu.vn', 'Student@2026', 'Ứng Viên A (usr_student_002)', this)">
              🙋 Ứng Viên A (Student 2)
            </button>
            <button class="btn btn-sm btn-secondary" id="btnPersona3" onclick="switchPersona('applicant2@scholink.edu.vn', 'Student@2026', 'Ứng Viên B (usr_student_003)', this)">
              🙋‍♂️ Ứng Viên B (Tranh Slot Cuối)
            </button>
          </div>
        </div>
      </div>

      <!-- Main Layout -->
      <div class="grid-2">
        <!-- Col 1: Form Tạo Đội & Roster Freeze -->
        <div>
          <div class="card">
            <div class="card-header">
              <h2 class="card-title">➕ Tạo Đội Thi Mới (Scholink AI Challenge)</h2>
              <span class="badge badge-purple">Trưởng đội chiếm 1 slot</span>
            </div>
            <div class="form-group">
              <label>Tên Đội Thi *</label>
              <input type="text" id="teamName" placeholder="Ví dụ: AI Vision Innovators">
            </div>
            <div class="form-group">
              <label>Mô tả & Vị trí/Kỹ năng cần tuyển</label>
              <textarea id="teamDesc" rows="2" placeholder="Cần tuyển: 1 Computer Vision Engineer (PyTorch), 1 UI/UX"></textarea>
            </div>
            <div class="grid-2">
              <div class="form-group">
                <label>Kích thước tối thiểu (minSize)</label>
                <input type="number" id="teamMin" value="2" min="1" max="10">
              </div>
              <div class="form-group">
                <label>Kích thước tối đa (maxSize)</label>
                <input type="number" id="teamMax" value="2" min="2" max="10">
              </div>
            </div>
            <button class="btn" id="btnCreateTeam" onclick="createTeam()">🚀 Tạo Đội Thi Mới</button>
          </div>

          <!-- Roster Freeze Module (F33) -->
          <div class="card">
            <div class="card-header">
              <h2 class="card-title">🔒 Khóa Roster Freeze & Nộp Đội (F33)</h2>
              <span class="badge badge-blue">Lease 10 Phút</span>
            </div>
            <div class="form-group">
              <label>Chọn Đội Thi</label>
              <select id="freezeTeamSelect" onchange="showTeamDetails()">
                <option value="">-- Chọn đội thi để xem chi tiết --</option>
              </select>
            </div>
            <div id="teamDetailsBox" class="console-box" style="margin-bottom: 1rem;">Chưa chọn đội thi.</div>
            <div style="display: flex; gap: 0.5rem; flex-wrap: wrap;">
              <button class="btn btn-danger btn-sm" onclick="prepareSubmission()">🔒 Khóa Roster Freeze (10 phút)</button>
              <button class="btn btn-success btn-sm" onclick="submitConsentTeam()">✍️ Gửi Consent Thành Viên</button>
              <button class="btn btn-secondary btn-sm" onclick="abortSubmission()">🔓 Mở Khóa Đội (Abort)</button>
            </div>
          </div>
        </div>

        <!-- Col 2: Danh Sách Đội & Quản Lý JoinRequest (SCHOL-33) -->
        <div>
          <!-- Leader Join Request Review Box (Chỉ hiện khi là Trưởng Đội) -->
          <div class="card" id="leaderRequestCard" style="border-color: rgba(16, 185, 129, 0.4); background: rgba(16, 185, 129, 0.05); display: none;">
            <div class="card-header">
              <div>
                <h2 class="card-title" style="color: #34d399;">📋 Yêu Cầu Xin Vào Đội (Dành Cho Trưởng Đội)</h2>
                <p class="card-desc" id="leaderRequestTeamDesc">Đội: Đang tải...</p>
              </div>
              <button class="btn btn-secondary btn-sm" onclick="loadLeaderJoinRequests()">🔄 Làm mới</button>
            </div>
            <div id="leaderRequestsContainer">
              <div style="color: var(--text-muted); font-size: 0.85rem;">Đang kiểm tra yêu cầu xin gia nhập...</div>
            </div>
          </div>

          <!-- Team List Card -->
          <div class="card">
            <div class="card-header">
              <div>
                <h2 class="card-title">👥 Danh Sách Đội Thi Theo Cuộc Thi</h2>
                <p class="card-desc">Cập nhật số slot theo thời gian thực từ máy chủ.</p>
              </div>
              <button class="btn btn-secondary btn-sm" onclick="loadTeams()">🔄 Tải lại</button>
            </div>
            <div id="teamsListContainer" style="display: flex; flex-direction: column; gap: 1rem;">
              <div style="color: var(--text-muted); font-size: 0.85rem; text-align: center; padding: 2rem;">Đang tải danh sách đội thi...</div>
            </div>
          </div>
        </div>
      </div>
    </div>

    <!-- TAB 4: CHAT MONOTONIC SEQ & OUTBOX (F24) -->
    <div id="tab-chat" class="tab-content">
      <div class="card">
        <div class="card-header">
          <div>
            <h2 class="card-title">💬 Trò Chuyện Nhóm & Thứ Tự Tin Nhắn Seq Tuyệt Đối (F24)</h2>
            <p class="card-desc">Bảo toàn thứ tự tuần tự không gián đoạn (Monotonic Seq), chống gửi trùng ClientMsgId và Outbox pattern.</p>
          </div>
          <button class="btn btn-secondary btn-sm" onclick="loadChatRooms()">🔄 Làm mới phòng</button>
        </div>

        <div class="chat-layout">
          <div class="chat-rooms" id="chatRoomsList">
            <div style="color: var(--text-muted); font-size: 0.85rem;">Đang tải danh sách phòng...</div>
          </div>

          <div class="chat-messages">
            <div class="message-stream" id="messageStream">
              <div style="color: var(--text-muted); text-align: center; margin: auto;">Chọn một phòng chat ở cột bên trái để bắt đầu.</div>
            </div>
            <div style="display: flex; gap: 0.5rem; margin-top: 0.75rem;">
              <input type="text" id="chatInput" placeholder="Nhập tin nhắn kiểm thử thứ tự Seq..." onkeydown="if(event.key==='Enter') sendChatMessage()">
              <button class="btn" onclick="sendChatMessage()">Gửi Tin</button>
            </div>
          </div>
        </div>
      </div>
    </div>

    <!-- TAB 5: HEALTH & TOPOLOGY (F06) -->
    <div id="tab-health" class="tab-content">
      <div class="card">
        <div class="card-header">
          <div>
            <h2 class="card-title">🩺 Trạng Thái Hạ Tầng 5 Microservices (F06)</h2>
            <p class="card-desc">Topology Microservices Ecosystem phân tán kết nối qua API Gateway Port 3000.</p>
          </div>
          <button class="btn btn-secondary btn-sm" onclick="checkHealth()">🔄 Kiểm tra lại</button>
        </div>

        <div class="grid-3" id="servicesHealthGrid">
          <div class="card" style="margin: 0; background: rgba(30, 41, 59, 0.4);">
            <div style="display: flex; justify-content: space-between; align-items: center; margin-bottom: 0.5rem;">
              <strong>🚪 API Gateway</strong>
              <span class="health-pill"><span class="status-dot"></span> Port 3000</span>
            </div>
            <p style="font-size: 0.8rem; color: var(--text-muted);">Reverse Proxy, Correlation ID & Swagger UI</p>
          </div>
          <div class="card" style="margin: 0; background: rgba(30, 41, 59, 0.4);">
            <div style="display: flex; justify-content: space-between; align-items: center; margin-bottom: 0.5rem;">
              <strong>👤 Identity Service</strong>
              <span class="health-pill"><span class="status-dot"></span> Port 3001</span>
            </div>
            <p style="font-size: 0.8rem; color: var(--text-muted);">Auth, Passport, Consent, Organizations</p>
          </div>
          <div class="card" style="margin: 0; background: rgba(30, 41, 59, 0.4);">
            <div style="display: flex; justify-content: space-between; align-items: center; margin-bottom: 0.5rem;">
              <strong>🎓 Opportunity Service</strong>
              <span class="health-pill"><span class="status-dot"></span> Port 3002</span>
            </div>
            <p style="font-size: 0.8rem; color: var(--text-muted);">Catalog, Cursor Filter, Applications, Kanban</p>
          </div>
          <div class="card" style="margin: 0; background: rgba(30, 41, 59, 0.4);">
            <div style="display: flex; justify-content: space-between; align-items: center; margin-bottom: 0.5rem;">
              <strong>🤝 Collaboration Service</strong>
              <span class="health-pill"><span class="status-dot"></span> Port 3003</span>
            </div>
            <p style="font-size: 0.8rem; color: var(--text-muted);">Atomic Team, Roster Freeze, Chat Seq & Outbox</p>
          </div>
          <div class="card" style="margin: 0; background: rgba(30, 41, 59, 0.4);">
            <div style="display: flex; justify-content: space-between; align-items: center; margin-bottom: 0.5rem;">
              <strong>💳 Billing Service</strong>
              <span class="health-pill"><span class="status-dot"></span> Port 3004</span>
            </div>
            <p style="font-size: 0.8rem; color: var(--text-muted);">Integer Wallet, Topup Sandbox, Purchase SKU</p>
          </div>
          <div class="card" style="margin: 0; background: rgba(30, 41, 59, 0.4);">
            <div style="display: flex; justify-content: space-between; align-items: center; margin-bottom: 0.5rem;">
              <strong>🔔 Notification Service</strong>
              <span class="health-pill"><span class="status-dot"></span> Port 3005</span>
            </div>
            <p style="font-size: 0.8rem; color: var(--text-muted);">In-app Mailbox, Deadline Reminders & MQTT</p>
          </div>
        </div>

        <div style="margin-top: 1.5rem;">
          <h4 style="font-size: 0.9rem; margin-bottom: 0.5rem;">Console Trạng Thái Hệ Thống</h4>
          <div id="healthConsole" class="console-box">Đang kết nối tới Gateway...</div>
        </div>
      </div>
    </div>

    <!-- TAB 6: CRAWLER & CẢNH BÁO NGUỒN (FR-CRAWL-08) -->
    <div id="tab-crawler" class="tab-content">
      <div class="card">
        <div class="card-header">
          <div>
            <h2 class="card-title">🕷️ Giám Sát Thu Thập, Retry & Cảnh Báo Nguồn (FR-CRAWL-08)</h2>
            <p class="card-desc">Theo dõi số lấy / loại / gộp / công bố / lỗi. Hết 3 nhịp retry chuyển DEGRADED, Admin có thể tắt và chạy lại.</p>
          </div>
          <button class="btn btn-secondary btn-sm" onclick="loadCrawlerDashboard()">🔄 Tải lại</button>
        </div>

        <!-- Metric KPI Cards -->
        <div style="display: grid; grid-template-columns: repeat(auto-fit, minmax(130px, 1fr)); gap: 1rem; margin-bottom: 1.5rem;">
          <div class="metric-card" style="background: rgba(30, 41, 59, 0.5); padding: 1rem; border-radius: 8px; border: 1px solid var(--card-border);">
            <div style="font-size: 0.75rem; color: var(--text-muted); text-transform: uppercase;">📥 Số Lấy (Fetched)</div>
            <div id="crawlFetched" style="font-size: 1.5rem; font-weight: 800; color: #60a5fa; margin-top: 0.25rem;">0</div>
          </div>
          <div class="metric-card" style="background: rgba(30, 41, 59, 0.5); padding: 1rem; border-radius: 8px; border: 1px solid var(--card-border);">
            <div style="font-size: 0.75rem; color: var(--text-muted); text-transform: uppercase;">🚫 Số Loại (Rejected)</div>
            <div id="crawlRejected" style="font-size: 1.5rem; font-weight: 800; color: #f87171; margin-top: 0.25rem;">0</div>
          </div>
          <div class="metric-card" style="background: rgba(30, 41, 59, 0.5); padding: 1rem; border-radius: 8px; border: 1px solid var(--card-border);">
            <div style="font-size: 0.75rem; color: var(--text-muted); text-transform: uppercase;">🔄 Số Gộp (Merged)</div>
            <div id="crawlMerged" style="font-size: 1.5rem; font-weight: 800; color: #c084fc; margin-top: 0.25rem;">0</div>
          </div>
          <div class="metric-card" style="background: rgba(30, 41, 59, 0.5); padding: 1rem; border-radius: 8px; border: 1px solid var(--card-border);">
            <div style="font-size: 0.75rem; color: var(--text-muted); text-transform: uppercase;">✅ Số Công Bố (Published)</div>
            <div id="crawlPublished" style="font-size: 1.5rem; font-weight: 800; color: #34d399; margin-top: 0.25rem;">0</div>
          </div>
          <div class="metric-card" style="background: rgba(30, 41, 59, 0.5); padding: 1rem; border-radius: 8px; border: 1px solid var(--card-border);">
            <div style="font-size: 0.75rem; color: var(--text-muted); text-transform: uppercase;">⚠️ Số Lỗi (Errors)</div>
            <div id="crawlErrors" style="font-size: 1.5rem; font-weight: 800; color: #fbbf24; margin-top: 0.25rem;">0</div>
          </div>
        </div>

        <!-- Bảng danh sách nguồn thu thập -->
        <h3 style="font-size: 1.05rem; margin-bottom: 0.75rem;">📋 Danh Sách Nguồn Crawl & Trạng Thái Retry</h3>
        <div style="overflow-x: auto; margin-bottom: 1.5rem;">
          <table style="width: 100%; border-collapse: collapse; font-size: 0.85rem;">
            <thead>
              <tr style="border-bottom: 1px solid var(--card-border); text-align: left; color: var(--text-muted);">
                <th style="padding: 0.6rem;">Nguồn / Tên</th>
                <th style="padding: 0.6rem;">Loại</th>
                <th style="padding: 0.6rem;">Trạng Thái</th>
                <th style="padding: 0.6rem;">Nhịp Retry</th>
                <th style="padding: 0.6rem;">Lấy / Loại / Gộp / Công Bố</th>
                <th style="padding: 0.6rem;">Hành Động Admin</th>
              </tr>
            </thead>
            <tbody id="crawlerSourcesTable">
              <tr><td colspan="6" style="padding: 1rem; text-align: center; color: var(--text-muted);">Đang tải danh sách nguồn...</td></tr>
            </tbody>
          </table>
        </div>

        <!-- Bảng Cảnh báo lỗi & Nhật ký sự kiện -->
        <h3 style="font-size: 1.05rem; margin-bottom: 0.75rem;">🚨 Nhật Ký Cảnh Báo & Job Lỗi (Alert Log)</h3>
        <div id="crawlerAlertsBox" class="console-box" style="height: 180px; overflow-y: auto;">
          Chưa có cảnh báo lỗi nào phát sinh. Hệ thống hoạt động bình thường.
        </div>
      </div>
    </div>

    <!-- TAB 7: THỐNG KÊ BO & DEMO (FR-ADM-03) -->
    <div id="tab-analytics" class="tab-content">
      <div class="card">
        <div class="card-header">
          <div>
            <h2 class="card-title">📊 Dashboard Thống Kê Theo Business Objectives (FR-ADM-03)</h2>
            <p class="card-desc">Định nghĩa mẫu số, kỳ đo rõ ràng. Phân biệt Application với External Mark, Sandbox với Tiền Thật. Số liệu không tính PII hoặc body chat/email.</p>
          </div>
          <button class="btn btn-secondary btn-sm" onclick="loadBoDashboard()">🔄 Tải lại</button>
        </div>

        <!-- 3 Thẻ Phân Tách Nghiệm Thu Cốt Lõi -->
        <div style="display: grid; grid-template-columns: repeat(auto-fit, minmax(280px, 1fr)); gap: 1rem; margin-bottom: 1.5rem;">
          <!-- Card 1: Application vs External Mark -->
          <div style="background: rgba(30, 41, 59, 0.4); border: 1px solid rgba(59, 130, 246, 0.3); border-radius: 8px; padding: 1.2rem;">
            <div style="font-weight: 700; color: #60a5fa; margin-bottom: 0.5rem; display: flex; align-items: center; gap: 0.5rem;">
              <span>📁</span> Phân Định Hồ Sơ Nộp (WF05)
            </div>
            <div style="display: flex; justify-content: space-between; margin: 0.6rem 0; font-size: 0.9rem;">
              <span>Đơn nộp trực tiếp (In-App Application):</span>
              <strong id="boAppCount" style="color: #34d399;">0</strong>
            </div>
            <div style="display: flex; justify-content: space-between; margin: 0.6rem 0; font-size: 0.9rem;">
              <span>Tự đánh dấu nguồn ngoài (External Mark):</span>
              <strong id="boExtMarkCount" style="color: #c084fc;">0</strong>
            </div>
            <p style="font-size: 0.75rem; color: var(--text-muted); margin-top: 0.75rem; line-height: 1.4;">
              🔒 <em>Nghiệm thu: Cơ hội ngoài lưu trong <code>external_registrations</code>, không thành Application, không vào Kanban xét duyệt và không tính điểm phổ biến A.</em>
            </p>
          </div>

          <!-- Card 2: Sandbox vs Tiền Thật -->
          <div style="background: rgba(30, 41, 59, 0.4); border: 1px solid rgba(16, 185, 129, 0.3); border-radius: 8px; padding: 1.2rem;">
            <div style="font-weight: 700; color: #34d399; margin-bottom: 0.5rem; display: flex; align-items: center; gap: 0.5rem;">
              <span>💳</span> Phân Định Tiền Tệ & Sandbox (BO05)
            </div>
            <div style="display: flex; justify-content: space-between; margin: 0.6rem 0; font-size: 0.9rem;">
              <span>Giao dịch Sandbox thử nghiệm:</span>
              <strong id="boSandboxCount" style="color: #60a5fa;">12 GD (6.000.000 đ)</strong>
            </div>
            <div style="display: flex; justify-content: space-between; margin: 0.6rem 0; font-size: 0.9rem;">
              <span>Doanh thu tiền thật (Production):</span>
              <strong style="color: #9ca3af;">0 đ (Sandbox Only)</strong>
            </div>
            <p style="font-size: 0.75rem; color: var(--text-muted); margin-top: 0.75rem; line-height: 1.4;">
              ⚠️ <em>Nghiệm thu: Tuân thủ quy định BO05 — Tuyệt đối không xem giao dịch sandbox là doanh thu thương mại thật.</em>
            </p>
          </div>

          <!-- Card 3: 20 Học bổng + 20 Cuộc thi -->
          <div style="background: rgba(30, 41, 59, 0.4); border: 1px solid rgba(245, 158, 11, 0.3); border-radius: 8px; padding: 1.2rem;">
            <div style="font-weight: 700; color: #fbbf24; margin-bottom: 0.5rem; display: flex; align-items: center; gap: 0.5rem;">
              <span>🎓</span> Dữ Liệu Nguồn & Lịch Đã Kiểm
            </div>
            <div style="display: flex; justify-content: space-between; margin: 0.6rem 0; font-size: 0.9rem;">
              <span>Tổng cơ hội Catalog:</span>
              <strong id="boTotalOpps" style="color: #fbbf24;">40 cơ hội</strong>
            </div>
            <div style="display: flex; justify-content: space-between; margin: 0.6rem 0; font-size: 0.9rem;">
              <span>Cơ cấu danh mục:</span>
              <strong style="color: var(--text);">20 Học bổng + 20 Cuộc thi</strong>
            </div>
            <p style="font-size: 0.75rem; color: var(--text-muted); margin-top: 0.75rem; line-height: 1.4;">
              🕒 <em>100% cơ hội có nguồn kiểm chứng, múi giờ IANA chuẩn <code>Asia/Ho_Chi_Minh</code>, logic hạn chót và mốc nhắc 7d/3d/1d hợp lệ.</em>
            </p>
          </div>
        </div>

        <!-- Bảng 6 Chỉ Tiêu Chiến Lược BO01 - BO06 -->
        <h3 style="font-size: 1.05rem; margin-bottom: 0.75rem;">🎯 Bảng Chỉ Số Chiến Lược Business Objectives (BO01 - BO06)</h3>
        <div style="overflow-x: auto; margin-bottom: 1.5rem;">
          <table style="width: 100%; border-collapse: collapse; font-size: 0.85rem;">
            <thead>
              <tr style="border-bottom: 1px solid var(--card-border); text-align: left; color: var(--text-muted);">
                <th style="padding: 0.6rem;">Mã BO</th>
                <th style="padding: 0.6rem;">Chỉ Tiêu & Mục Tiêu</th>
                <th style="padding: 0.6rem;">Kỳ Đo (Period)</th>
                <th style="padding: 0.6rem;">Mẫu Số (Denominator Definition)</th>
                <th style="padding: 0.6rem;">Tử Số</th>
                <th style="padding: 0.6rem;">Tỷ Lệ Thực Tế</th>
                <th style="padding: 0.6rem;">Ngưỡng Đạt</th>
                <th style="padding: 0.6rem;">Đánh Giá</th>
              </tr>
            </thead>
            <tbody id="boMetricsTable">
              <tr><td colspan="8" style="padding: 1rem; text-align: center; color: var(--text-muted);">Đang tải số liệu thống kê...</td></tr>
            </tbody>
          </table>
        </div>

        <div style="font-size: 0.78rem; color: var(--text-muted); background: rgba(15, 23, 42, 0.6); padding: 0.75rem; border-radius: 6px; border: 1px solid var(--card-border);">
          🛡️ <strong>Cam kết Bảo mật Quyền riêng tư (FR-ADM-03):</strong> Số liệu thống kê được tổng hợp phi định danh. Tuyệt đối không thu thập, hiển thị hoặc tính toán dựa trên PII (Họ tên, email, CCCD/CMND) và không đọc nội dung body của chat hoặc email.
        </div>
      </div>
    </div>

    <!-- TAB 8: EMAIL OTP & PASSWORD RESET TEST CONSOLE -->
    <div id="tab-otp" class="tab-content">
      <div class="card">
        <div class="card-header">
          <div>
            <h2 class="card-title">📧 Kiểm Thử Email OTP (SMTP / Dev Fallback)</h2>
            <p class="card-desc">Gửi &amp; xác thực OTP trực tiếp qua API Gateway (<code>/api/v1/auth/*</code>), hiển thị kênh gửi thực tế (<code>SMTP</code> vs <code>DEV_PREVIEW</code>).</p>
          </div>
          <span id="otpChannelBadge" class="badge badge-blue">Chưa gửi</span>
        </div>

        <div class="grid-2">
          <div>
            <h3 style="font-size: 1rem; margin-bottom: 0.75rem;">1️⃣ Gửi &amp; Xác Thực OTP</h3>
            <div class="form-group">
              <label>Email nhận OTP *</label>
              <input type="email" id="otpEmailInput" placeholder="gatv3102006@gmail.com">
            </div>
            <div class="form-group">
              <label>Mục đích (Purpose)</label>
              <select id="otpPurposeSelect">
                <option value="VERIFY_EMAIL">VERIFY_EMAIL (Xác thực email)</option>
                <option value="RESET_PASSWORD">RESET_PASSWORD (Đặt lại mật khẩu)</option>
              </select>
            </div>
            <button class="btn" onclick="portalSendOtp()">📨 Gửi Mã OTP</button>

            <hr style="border: 0; border-top: 1px solid var(--card-border); margin: 1.25rem 0;">

            <div class="form-group">
              <label>Nhập mã OTP 6 chữ số từ hộp thư</label>
              <input type="text" id="otpVerifyCodeInput" maxlength="6" placeholder="Nhập 6 chữ số...">
            </div>
            <button class="btn btn-success" onclick="portalVerifyOtp()">✅ Xác Thực OTP</button>
          </div>

          <div>
            <h3 style="font-size: 1rem; margin-bottom: 0.75rem;">2️⃣ Quên Mật Khẩu &amp; Đặt Lại (FR-AUTH-03)</h3>
            <div class="form-group">
              <label>Email tài khoản *</label>
              <input type="email" id="forgotEmailInput" placeholder="student@scholink.edu.vn">
            </div>
            <button class="btn btn-secondary" onclick="portalForgotPassword()">🔑 Gửi OTP Đặt Lại Mật Khẩu</button>

            <hr style="border: 0; border-top: 1px solid var(--card-border); margin: 1.25rem 0;">

            <div class="form-group">
              <label>Mã OTP đặt lại</label>
              <input type="text" id="resetOtpCodeInput" maxlength="6" placeholder="6 chữ số từ email">
            </div>
            <div class="form-group">
              <label>Mật khẩu mới</label>
              <input type="password" id="resetNewPasswordInput" placeholder="Ít nhất 8 ký tự (chữ + số)">
            </div>
            <button class="btn" onclick="portalResetPassword()">🔒 Xác Nhận Đổi Mật Khẩu</button>
          </div>
        </div>

        <div style="margin-top: 1.25rem;">
          <div id="otpDeliverySummary" style="margin-bottom: 0.75rem; font-size: 0.875rem; color: var(--text-muted);">
            Nhấn <strong>Gửi Mã OTP</strong> để xem phản hồi kênh gửi (<code>SMTP</code> hoặc <code>DEV_PREVIEW</code>).
          </div>
          <div class="console-box" id="otpResultConsole">Chưa có thao tác OTP nào...</div>
        </div>
      </div>
    </div>

    <!-- TAB 9: WALLET & PAYOS TOPUP / RECONCILE / SKU -->
    <div id="tab-wallet" class="tab-content">
      <div class="card">
        <div class="card-header">
          <div>
            <h2 class="card-title">💳 Kiểm Thử Ví VND, Nạp Tiền PayOS &amp; Mua SKU</h2>
            <p class="card-desc">Tạo đơn nạp <code>PAYOS</code> (thật khi có key hoặc VietQR sandbox), mở <code>checkoutUrl</code>, đối soát <code>queryOrder</code> và mua gói SKU.</p>
          </div>
          <button class="btn btn-secondary btn-sm" onclick="portalLoadWallet()">🔄 Tải số dư</button>
        </div>

        <div class="grid-3" style="margin-bottom: 1.25rem;">
          <div style="background: rgba(30, 41, 59, 0.5); border: 1px solid var(--card-border); border-radius: 10px; padding: 1rem;">
            <div style="font-size: 0.8rem; color: var(--text-muted);">Tổng số dư (Balance)</div>
            <div id="portalWalletBalance" style="font-size: 1.4rem; font-weight: 800; color: #34d399; margin-top: 0.25rem;">-- đ</div>
          </div>
          <div style="background: rgba(30, 41, 59, 0.5); border: 1px solid var(--card-border); border-radius: 10px; padding: 1rem;">
            <div style="font-size: 0.8rem; color: var(--text-muted);">Đang tạm giữ (Held)</div>
            <div id="portalWalletHeld" style="font-size: 1.4rem; font-weight: 800; color: #fbbf24; margin-top: 0.25rem;">-- đ</div>
          </div>
          <div style="background: rgba(30, 41, 59, 0.5); border: 1px solid var(--card-border); border-radius: 10px; padding: 1rem;">
            <div style="font-size: 0.8rem; color: var(--text-muted);">Khả dụng (Available)</div>
            <div id="portalWalletAvailable" style="font-size: 1.4rem; font-weight: 800; color: #60a5fa; margin-top: 0.25rem;">-- đ</div>
          </div>
        </div>

        <div class="grid-2">
          <div>
            <h3 style="font-size: 1rem; margin-bottom: 0.75rem;">1️⃣ Xác thực &amp; Tạo đơn nạp PayOS</h3>
            <div style="display: flex; gap: 0.5rem; flex-wrap: wrap; margin-bottom: 0.9rem;">
              <button class="btn btn-secondary btn-sm" onclick="portalWalletDemoLogin()">🔑 Đăng nhập nhanh Student Demo</button>
              <span id="portalWalletUserBadge" class="badge badge-blue">Chưa đăng nhập</span>
            </div>
            <div class="form-group">
              <label>Số tiền nạp (VND, từ 10.000 - 5.000.000)</label>
              <input type="number" id="walletTopupAmount" value="50000" min="10000" max="5000000" step="10000">
            </div>
            <div class="form-group">
              <label>Cổng thanh toán (Provider)</label>
              <select id="walletTopupProvider">
                <option value="PAYOS">PAYOS (VietQR Thật nếu có key / Dev Mock)</option>
                <option value="SANDBOX">SANDBOX (Mô phỏng nội bộ)</option>
              </select>
            </div>
            <div style="display: flex; gap: 0.6rem; flex-wrap: wrap;">
              <button class="btn" onclick="portalCreateTopup()">⚡ Tạo Đơn Nạp &amp; QR</button>
              <button class="btn btn-secondary" onclick="portalCheckOrderStatus()">🔄 Kiểm tra Status</button>
              <button class="btn btn-success" onclick="portalReconcileOrder()">🔍 Đối soát PayOS</button>
              <button class="btn btn-danger" onclick="portalSimulateTopup()">🧪 Giả lập Thành công (Dev)</button>
            </div>

            <hr style="border: 0; border-top: 1px solid var(--card-border); margin: 1.25rem 0;">

            <h3 style="font-size: 1rem; margin-bottom: 0.75rem;">2️⃣ Mua Gói Dịch Vụ (SKU)</h3>
            <div class="form-group">
              <label>Chọn gói SKU</label>
              <select id="walletSkuSelect">
                <option value="VERIFICATION_BADGE">VERIFICATION_BADGE (29.000 đ)</option>
                <option value="PLUS_1_MONTH">PLUS_1_MONTH (49.000 đ)</option>
                <option value="OPPORTUNITY_BOOST">OPPORTUNITY_BOOST (99.000 đ)</option>
                <option value="PLUS_1_YEAR">PLUS_1_YEAR (499.000 đ)</option>
              </select>
            </div>
            <button class="btn" onclick="portalPurchaseSku()">🛒 Mua Gói Ngay</button>
          </div>

          <div>
            <h3 style="font-size: 1rem; margin-bottom: 0.75rem;">3️⃣ Thông tin QR / Checkout PayOS</h3>
            <div id="walletOrderPreview" style="background: rgba(15, 23, 42, 0.55); border: 1px solid var(--card-border); border-radius: 10px; padding: 1rem; min-height: 220px; margin-bottom: 1rem;">
              Chưa tạo đơn nạp nào. Hãy bấm <strong>Tạo Đơn Nạp &amp; QR</strong>.
            </div>
            <div class="console-box" id="walletConsole">Log Billing / PayOS sẽ hiện tại đây...</div>
          </div>
        </div>
      </div>
    </div>

  </main>

  <script>
    let activeRoomId = null;
    let cachedTeams = [];
    let currentReservation = null;

    function switchTab(tabId, btn) {
      document.querySelectorAll('.tab-content').forEach(el => el.classList.remove('active'));
      document.querySelectorAll('.nav-btn').forEach(el => el.classList.remove('active'));
      const target = document.getElementById('tab-' + tabId);
      if (target) target.classList.add('active');
      if (btn) btn.classList.add('active');

      if (tabId === 'admin') loadOrganizations();
      if (tabId === 'kanban') loadKanban();
      if (tabId === 'teams') loadTeams();
      if (tabId === 'chat') loadChatRooms();
      if (tabId === 'crawler') loadCrawlerDashboard();
      if (tabId === 'analytics') loadBoDashboard();
      if (tabId === 'wallet') portalLoadWallet();
      if (tabId === 'health') checkHealth();
    }

    // ==========================================
    // 1. ADMIN ORGANIZATIONS
    // ==========================================
    async function loadOrganizations() {
      try {
        const res = await fetch('/api/v1/admin/organizations');
        if (!res.ok) throw new Error('Không thể tải tổ chức (Mã: ' + res.status + ')');
        const orgs = await res.json();
        const tbody = document.getElementById('orgListBody');
        const select = document.getElementById('assignOrgSelect');

        if (!orgs || orgs.length === 0) {
          tbody.innerHTML = '<tr><td colspan="5" style="text-align: center; color: var(--text-muted);">Chưa có đơn vị tổ chức nào. Hãy tạo mới bên trên.</td></tr>';
          select.innerHTML = '<option value="">-- Chưa có tổ chức nào --</option>';
          return;
        }

        tbody.innerHTML = orgs.map(o => \`
          <tr>
            <td style="font-family: var(--mono); font-size: 0.8rem; color: #60a5fa;">\${o.id}</td>
            <td><strong>\${o.name}</strong></td>
            <td>\${o.email || '—'}</td>
            <td>\${o.taxCode || '—'}</td>
            <td><span class="badge badge-green">\${o.status}</span></td>
          </tr>
        \`).join('');

        select.innerHTML = orgs.map(o => \`<option value="\${o.id}">\${o.name} (\${o.id})</option>\`).join('');
      } catch (err) {
        document.getElementById('orgListBody').innerHTML = \`<tr><td colspan="5" style="color: var(--danger); text-align: center;">\${err.message}</td></tr>\`;
      }
    }

    async function createOrganization() {
      const name = document.getElementById('orgName').value.trim();
      const taxCode = document.getElementById('orgTax').value.trim();
      const email = document.getElementById('orgEmail').value.trim();
      const description = document.getElementById('orgDesc').value.trim();

      if (!name) return alert('Vui lòng nhập tên đơn vị tổ chức');

      try {
        const res = await fetch('/api/v1/admin/organizations', {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ name, taxCode, email, description })
        });
        const data = await res.json();
        if (!res.ok) throw new Error(data.error?.message || 'Lỗi tạo tổ chức');

        alert('✅ Đã tạo tổ chức thành công: ' + data.name);
        document.getElementById('orgName').value = '';
        document.getElementById('orgTax').value = '';
        document.getElementById('orgEmail').value = '';
        document.getElementById('orgDesc').value = '';
        loadOrganizations();
      } catch (err) {
        alert('❌ Lỗi: ' + err.message);
      }
    }

    async function assignOrganizer() {
      const orgId = document.getElementById('assignOrgSelect').value;
      const userEmail = document.getElementById('assignUserEmail').value.trim();
      const role = document.getElementById('assignRoleSelect').value;

      if (!orgId || !userEmail) return alert('Vui lòng chọn tổ chức và nhập email người dùng');

      try {
        const res = await fetch(\`/api/v1/admin/organizations/\${orgId}/assign-organizer\`, {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ userEmail, role })
        });
        const data = await res.json();
        if (!res.ok) throw new Error(data.error?.message || 'Lỗi cấp quyền');

        alert('✅ ' + (data.message || 'Cấp quyền Organizer thành công!'));
        document.getElementById('assignUserEmail').value = '';
      } catch (err) {
        alert('❌ Lỗi: ' + err.message);
      }
    }

    // ==========================================
    // 2. KANBAN ORGANIZER (F24)
    // ==========================================
    async function loadKanban() {
      const oppId = document.getElementById('kanbanOpportunitySelect').value;
      try {
        const res = await fetch(\`/api/v1/applications/organizer/kanban/\${oppId}\`);
        if (!res.ok) throw new Error('Không thể tải dữ liệu Kanban');
        const data = await res.json();

        const cols = ['APPLIED', 'REVIEWING', 'SHORTLISTED', 'INTERVIEW', 'ACCEPTED', 'REJECTED'];
        cols.forEach(col => {
          const list = data.columns[col] || [];
          document.getElementById('count-' + col).innerText = list.length;
          const container = document.getElementById('col-' + col);
          container.innerHTML = list.map(app => \`
            <div class="kanban-card">
              <div style="font-weight: 700; font-size: 0.85rem;">\${app.submissionType === 'TEAM' ? '👥 Đội thi' : '👤 Sinh viên'}</div>
              <div class="card-meta">ID: \${app.id.substring(0, 16)}...</div>
              <div class="card-meta">Profile ver: v\${app.profileVersion} | Rev: \${app.revision}</div>
              <div class="card-actions">
                \${col !== 'REVIEWING' ? \`<button class="btn btn-secondary btn-sm" onclick="moveKanban('\${app.id}', 'REVIEWING', \${app.version})">Duyệt</button>\` : ''}
                \${col !== 'SHORTLISTED' ? \`<button class="btn btn-secondary btn-sm" onclick="moveKanban('\${app.id}', 'SHORTLISTED', \${app.version})">Vòng trong</button>\` : ''}
                \${col !== 'ACCEPTED' ? \`<button class="btn btn-success btn-sm" onclick="moveKanban('\${app.id}', 'ACCEPTED', \${app.version})">Trúng tuyển</button>\` : ''}
                \${col !== 'REJECTED' ? \`<button class="btn btn-danger btn-sm" onclick="moveKanban('\${app.id}', 'REJECTED', \${app.version})">Loại</button>\` : ''}
              </div>
            </div>
          \`).join('');
        });
      } catch (err) {
        console.error(err);
      }
    }

    async function moveKanban(appId, status, expectedVersion) {
      try {
        const res = await fetch(\`/api/v1/applications/\${appId}/status\`, {
          method: 'PATCH',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ status, expectedVersion })
        });
        const data = await res.json();
        if (!res.ok) throw new Error(data.error?.message || 'Lỗi cập nhật');
        loadKanban();
      } catch (err) {
        alert('❌ Lỗi: ' + err.message);
      }
    }

    // ==========================================
    // 3. TEAMS, JOIN REQUESTS & DEMO (SCHOL-32 & SCHOL-33)
    // ==========================================
    let currentAuthToken = '';
    let currentUserId = 'usr_student_001';
    let currentUserName = 'Trưởng Đội BK AI (usr_student_001)';
    let currentLeaderTeam = null;

    async function switchPersona(email, password, name, btn) {
      document.querySelectorAll('#btnPersona1, #btnPersona2, #btnPersona3').forEach(b => {
        b.classList.remove('btn-primary');
        b.classList.add('btn-secondary');
      });
      if (btn) {
        btn.classList.remove('btn-secondary');
        btn.classList.add('btn-primary');
      }

      const badge = document.getElementById('currentPersonaBadge');
      const emailSpan = document.getElementById('currentPersonaEmail');
      badge.innerText = 'Đang đăng nhập...';

      try {
        const res = await fetch('/api/v1/auth/login', {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ email, password })
        });
        const data = await res.json();
        if (!res.ok) throw new Error(data.error?.message || 'Đăng nhập thất bại');

        currentAuthToken = data.accessToken;
        currentUserId = data.user.id;
        currentUserName = name;

        badge.innerText = name;
        emailSpan.innerText = '(' + email + ')';
        badge.className = 'badge badge-green';

        loadTeams();
      } catch (err) {
        badge.innerText = 'Lỗi xác thực';
        badge.className = 'badge badge-danger';
        alert('❌ Không thể đăng nhập Persona: ' + err.message);
      }
    }

    async function loadTeams() {
      const container = document.getElementById('teamsListContainer');
      const select = document.getElementById('freezeTeamSelect');
      if (!currentAuthToken) {
        // Tự động khởi tạo Persona 1 mặc định khi mở tab
        await switchPersona('student@scholink.edu.vn', 'Student@2026', 'Trưởng Đội BK AI (usr_student_001)', document.getElementById('btnPersona1'));
        return;
      }

      try {
        const res = await fetch('/api/v1/teams/competitions/opp_scholink_ai_challenge_2026');
        if (!res.ok) throw new Error('Không thể tải danh sách đội thi');
        cachedTeams = await res.json();

        // Update select for Roster Freeze
        select.innerHTML = '<option value="">-- Chọn đội thi để xem chi tiết --</option>' + 
          cachedTeams.map(t => \`<option value="\${t.id}">\${t.name} (Status: \${t.status}, Thành viên: \${t.members.length}/\${t.maxSize})</option>\`).join('');

        // Find if current user is leader of any team
        currentLeaderTeam = cachedTeams.find(t => t.leaderId === currentUserId);
        const leaderCard = document.getElementById('leaderRequestCard');
        if (currentLeaderTeam) {
          leaderCard.style.display = 'block';
          document.getElementById('leaderRequestTeamDesc').innerText = 'Đội: ' + currentLeaderTeam.name + ' (' + currentLeaderTeam.members.length + '/' + currentLeaderTeam.maxSize + ' thành viên)';
          loadLeaderJoinRequests();
        } else {
          leaderCard.style.display = 'none';
        }

        if (!cachedTeams || cachedTeams.length === 0) {
          container.innerHTML = '<div style="color: var(--text-muted); text-align: center; padding: 2rem;">Chưa có đội thi nào. Hãy tạo đội mới bên trái!</div>';
          return;
        }

        container.innerHTML = cachedTeams.map(team => {
          const isMember = team.members.some(m => m.studentId === currentUserId);
          const isLeader = team.leaderId === currentUserId;
          const isFull = team.members.length >= team.maxSize;
          const isSubmitting = team.status === 'SUBMITTING' || team.status === 'SUBMITTED';

          let actionBtnHtml = '';
          if (isLeader) {
            actionBtnHtml = '<span class="badge badge-purple">👑 Bạn là Trưởng đội</span>';
          } else if (isMember) {
            actionBtnHtml = '<span class="badge badge-green" style="margin-right: 0.5rem;">✅ Thành viên</span>' +
              '<button class="btn btn-danger btn-sm" onclick="leaveTeam(\'' + team.id + '\')">Rời Đội</button>';
          } else if (isFull) {
            actionBtnHtml = '<span class="badge badge-danger">🔒 Đã đủ slot (' + team.members.length + '/' + team.maxSize + ')</span>';
          } else if (isSubmitting) {
            actionBtnHtml = '<span class="badge badge-blue">⏳ Đang nộp hồ sơ</span>';
          } else {
            actionBtnHtml = '<button class="btn btn-sm" style="background: linear-gradient(135deg, #3b82f6, #8b5cf6);" onclick="sendJoinRequestPrompt(\'' + team.id + '\', \'' + team.name + '\')">' +
              '➕ Xin Vào Đội' +
              '</button>';
          }

          const membersListHtml = team.members.map(m => 
            '<span style="font-size: 0.75rem; padding: 0.2rem 0.5rem; border-radius: 4px; background: rgba(255,255,255,0.06); font-family: var(--mono);">' +
              (m.role === 'LEADER' ? '👑 ' : '👤 ') + m.studentId + ' (' + m.role + ')' +
            '</span>'
          ).join(' ');

          return '<div class="card" style="margin-bottom: 0; background: rgba(15, 23, 42, 0.6); border-color: ' + (isLeader ? 'rgba(139, 92, 246, 0.5)' : 'var(--card-border)') + ';">' +
            '<div style="display: flex; justify-content: space-between; align-items: flex-start; gap: 1rem;">' +
              '<div>' +
                '<div style="display: flex; align-items: center; gap: 0.5rem;">' +
                  '<strong style="font-size: 1.05rem;">' + team.name + '</strong>' +
                  '<span class="badge ' + (team.status === 'FORMING' ? 'badge-blue' : (team.status === 'ACTIVE' ? 'badge-green' : 'badge-purple')) + '">' + team.status + '</span>' +
                '</div>' +
                '<div style="font-size: 0.85rem; color: var(--text-muted); margin: 0.35rem 0;">' +
                  (team.description || 'Chưa có mô tả mục tiêu.') +
                '</div>' +
                '<div style="font-size: 0.8rem; color: #60a5fa; margin-bottom: 0.5rem;">' +
                  '🎯 Slots: <strong>' + team.members.length + '/' + team.maxSize + '</strong> (Yêu cầu min: ' + team.minSize + ')' +
                '</div>' +
                '<div style="display: flex; gap: 0.35rem; flex-wrap: wrap; align-items: center;">' +
                  '<span style="font-size: 0.75rem; color: var(--text-muted);">Thành viên:</span>' +
                  membersListHtml +
                '</div>' +
              '</div>' +
              '<div style="display: flex; flex-direction: column; align-items: flex-end; gap: 0.5rem;">' +
                actionBtnHtml +
              '</div>' +
            '</div>' +
          '</div>';
        }).join('');

      } catch (err) {
        container.innerHTML = '<div style="color: var(--danger); text-align: center; padding: 1rem;">' + err.message + '</div>';
      }
    }

    async function sendJoinRequestPrompt(teamId, teamName) {
      if (!currentAuthToken) return alert('Vui lòng chọn tài khoản kiểm thử Persona trước!');
      const message = prompt('Nhập lời nhắn xin gia nhập đội [' + teamName + ']:', 'Em chào anh, em muốn tham gia mảng Computer Vision');
      if (message === null) return;

      try {
        const res = await fetch('/api/v1/teams/' + teamId + '/join-requests', {
          method: 'POST',
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer ' + currentAuthToken,
            'Idempotency-Key': 'idemp_' + Date.now()
          },
          body: JSON.stringify({ message })
        });
        const data = await res.json();
        if (!res.ok) {
          throw new Error(data.error?.message || 'Lỗi gửi yêu cầu gia nhập');
        }
        alert('✅ Đã gửi yêu cầu gia nhập thành công tới đội [' + teamName + ']!');
        loadTeams();
      } catch (err) {
        alert('❌ Lỗi: ' + err.message);
      }
    }

    async function loadLeaderJoinRequests() {
      if (!currentLeaderTeam || !currentAuthToken) return;
      const container = document.getElementById('leaderRequestsContainer');
      try {
        const res = await fetch('/api/v1/teams/' + currentLeaderTeam.id + '/join-requests', {
          headers: { 'Authorization': 'Bearer ' + currentAuthToken }
        });
        const data = await res.json();
        if (!res.ok) throw new Error(data.error?.message || 'Không thể tải yêu cầu');

        const pendingRequests = data.filter(r => r.status === 'PENDING');
        if (!pendingRequests || pendingRequests.length === 0) {
          container.innerHTML = '<div style="color: var(--text-muted); font-size: 0.85rem; padding: 0.5rem 0;">Hiện không có yêu cầu nào đang chờ duyệt.</div>';
          return;
        }

        container.innerHTML = pendingRequests.map(r => 
          '<div style="background: rgba(15, 23, 42, 0.7); border: 1px solid var(--card-border); border-radius: 8px; padding: 0.75rem; margin-bottom: 0.5rem; display: flex; justify-content: space-between; align-items: center; gap: 0.5rem;">' +
            '<div>' +
              '<div style="font-weight: 700; font-size: 0.85rem; color: #38bdf8;">👤 ' + r.applicantId + '</div>' +
              '<div style="font-size: 0.8rem; color: var(--text); margin: 0.2rem 0;">"' + (r.message || 'Không có lời nhắn') + '"</div>' +
              '<div style="font-size: 0.7rem; color: var(--text-muted); font-family: var(--mono);">' + new Date(r.appliedAt).toLocaleString('vi-VN') + '</div>' +
            '</div>' +
            '<div style="display: flex; gap: 0.4rem;">' +
              '<button class="btn btn-success btn-sm" id="btnAccept_' + r.id + '" onclick="reviewJoinRequest(\'' + currentLeaderTeam.id + '\', \'' + r.id + '\', \'ACCEPT\', this)">' +
                '✅ Duyệt Vào Đội' +
              '</button>' +
              '<button class="btn btn-danger btn-sm" id="btnReject_' + r.id + '" onclick="reviewJoinRequest(\'' + currentLeaderTeam.id + '\', \'' + r.id + '\', \'REJECT\', this)">' +
                '❌ Từ Chối' +
              '</button>' +
            '</div>' +
          '</div>'
        ).join('');
      } catch (err) {
        container.innerHTML = '<div style="color: var(--danger); font-size: 0.85rem;">' + err.message + '</div>';
      }
    }

    async function reviewJoinRequest(teamId, requestId, decision, btn) {
      if (!currentAuthToken) return alert('Vui lòng chọn tài khoản trưởng đội!');
      if (btn) {
        btn.disabled = true;
        btn.innerText = 'Đang xử lý...';
      }

      try {
        const res = await fetch('/api/v1/teams/' + teamId + '/join-requests/' + requestId + '/review', {
          method: 'POST',
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer ' + currentAuthToken,
            'Idempotency-Key': 'idemp_review_' + Date.now()
          },
          body: JSON.stringify({ decision })
        });
        const data = await res.json();
        if (!res.ok) {
          throw new Error(data.error?.message || 'Lỗi xử lý yêu cầu gia nhập');
        }

        alert('✅ Đã ' + (decision === 'ACCEPT' ? 'DUYỆT THÀNH VIÊN VÀO ĐỘI' : 'TỪ CHỐI YÊU CẦU') + ' thành công!');
        loadTeams();
      } catch (err) {
        alert('❌ Lỗi: ' + err.message);
        if (btn) {
          btn.disabled = false;
          btn.innerText = decision === 'ACCEPT' ? '✅ Duyệt Vào Đội' : '❌ Từ Chối';
        }
      }
    }

    async function leaveTeam(teamId) {
      if (!currentAuthToken) return alert('Vui lòng chọn tài khoản kiểm thử!');
      if (!confirm('Bạn có chắc chắn muốn rời đội thi này không?')) return;

      try {
        const res = await fetch('/api/v1/teams/' + teamId + '/leave', {
          method: 'POST',
          headers: {
            'Authorization': 'Bearer ' + currentAuthToken,
            'Idempotency-Key': 'idemp_leave_' + Date.now()
          }
        });
        const data = await res.json();
        if (!res.ok) throw new Error(data.error?.message || 'Lỗi rời đội');

        alert('✅ Đã rời đội thi thành công!');
        loadTeams();
      } catch (err) {
        alert('❌ Lỗi: ' + err.message);
      }
    }

    async function createTeam() {
      if (!currentAuthToken) return alert('Vui lòng chọn tài khoản kiểm thử trước!');
      const name = document.getElementById('teamName').value.trim();
      const description = document.getElementById('teamDesc').value.trim();
      const minSize = parseInt(document.getElementById('teamMin').value, 10);
      const maxSize = parseInt(document.getElementById('teamMax').value, 10);

      if (!name) return alert('Vui lòng nhập tên đội thi');
      const btn = document.getElementById('btnCreateTeam');
      btn.disabled = true;
      btn.innerText = 'Đang tạo đội...';

      try {
        const res = await fetch('/api/v1/teams', {
          method: 'POST',
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer ' + currentAuthToken,
            'Idempotency-Key': 'idemp_create_' + Date.now()
          },
          body: JSON.stringify({
            competitionId: 'opp_scholink_ai_challenge_2026',
            name,
            description,
            minSize,
            maxSize
          })
        });
        const data = await res.json();
        if (!res.ok) throw new Error(data.error?.message || 'Lỗi tạo đội');

        alert('✅ Đã tạo đội thành công: ' + data.name);
        document.getElementById('teamName').value = '';
        document.getElementById('teamDesc').value = '';
        loadTeams();
      } catch (err) {
        alert('❌ Lỗi: ' + err.message);
      } finally {
        btn.disabled = false;
        btn.innerText = '🚀 Tạo Đội Thi Mới';
      }
    }

    function showTeamDetails() {
      const teamId = document.getElementById('freezeTeamSelect').value;
      const team = cachedTeams.find(t => t.id === teamId);
      const box = document.getElementById('teamDetailsBox');
      if (!team) {
        box.innerText = 'Chưa chọn đội thi.';
        return;
      }
      box.innerText = JSON.stringify({
        id: team.id,
        name: team.name,
        leaderId: team.leaderId,
        status: team.status,
        rosterVersion: team.rosterVersion,
        fencingToken: team.fencingToken,
        membersCount: team.members.length,
        members: team.members,
        currentReservationId: team.currentReservationId
      }, null, 2);
    }

    async function prepareSubmission() {
      const teamId = document.getElementById('freezeTeamSelect').value;
      if (!teamId) return alert('Vui lòng chọn đội thi trước');
      if (!currentAuthToken) return alert('Vui lòng chọn tài khoản kiểm thử!');

      try {
        const res = await fetch('/api/v1/teams/' + teamId + '/prepare-submission', {
          method: 'POST',
          headers: {
            'Authorization': 'Bearer ' + currentAuthToken,
            'Idempotency-Key': 'idemp_freeze_' + Date.now()
          }
        });
        const data = await res.json();
        if (!res.ok) throw new Error(data.error?.message || 'Lỗi chuẩn bị nộp');

        currentReservation = data;
        alert('🔒 Đã Khóa Roster Freeze thành công!\nReservation ID: ' + data.reservationId + '\nFencing Token: ' + data.fencingToken + '\nThời hạn Lease: 10 phút');
        loadTeams();
      } catch (err) {
        alert('❌ Lỗi: ' + err.message);
      }
    }

    async function submitConsentTeam() {
      if (!currentReservation) return alert('Chưa có Reservation nào đang chuẩn bị nộp');
      if (!currentAuthToken) return alert('Vui lòng chọn tài khoản kiểm thử!');
      try {
        const res = await fetch('/api/v1/teams/submissions/' + currentReservation.reservationId + '/consents', {
          method: 'POST',
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer ' + currentAuthToken,
            'Idempotency-Key': 'idemp_consent_' + Date.now()
          },
          body: JSON.stringify({
            snapshotId: 'snp_demo_2026',
            payloadHash: 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855'
          })
        });
        const data = await res.json();
        if (!res.ok) throw new Error(data.error?.message || 'Lỗi gửi consent');
        alert('✍️ Ghi nhận Consent thành công! (' + data.consentsCount + '/' + data.totalMembers + ' thành viên đã ký). Đủ điều kiện: ' + (data.hasAllConsents ? 'CÓ' : 'CHƯA'));
      } catch (err) {
        alert('❌ Lỗi: ' + err.message);
      }
    }

    async function abortSubmission() {
      if (!currentReservation) return alert('Chưa có Reservation nào');
      if (!currentAuthToken) return alert('Vui lòng chọn tài khoản kiểm thử!');
      try {
        const res = await fetch('/api/v1/teams/submissions/' + currentReservation.reservationId + '/abort', {
          method: 'POST',
          headers: {
            'Authorization': 'Bearer ' + currentAuthToken,
            'Idempotency-Key': 'idemp_abort_' + Date.now()
          }
        });
        const data = await res.json();
        if (!res.ok) throw new Error(data.error?.message || 'Lỗi hủy nộp');
        alert('🔓 Đã giải phóng Roster Freeze cho đội!');
        currentReservation = null;
        loadTeams();
      } catch (err) {
        alert('❌ Lỗi: ' + err.message);
      }
    }

    // ==========================================
    // 4. CHAT MONOTONIC SEQ (F24)
    // ==========================================
    async function loadChatRooms() {
      try {
        const res = await fetch('/api/v1/chats/rooms');
        if (!res.ok) throw new Error('Không thể tải phòng chat');
        const rooms = await res.json();
        const list = document.getElementById('chatRoomsList');

        if (!rooms || rooms.length === 0) {
          list.innerHTML = '<div style="color: var(--text-muted); font-size: 0.85rem;">Chưa có phòng chat. Hãy tạo đội thi để tự sinh phòng.</div>';
          return;
        }

        list.innerHTML = rooms.map(r => \`
          <div class="room-item \${activeRoomId === r.id ? 'active' : ''}" onclick="selectRoom('\${r.id}')">
            <div style="font-weight: 700; font-size: 0.875rem;">\${r.type === 'TEAM' ? '👥 Phòng Đội Thi' : '💬 Chat 1-1'}</div>
            <div style="font-size: 0.75rem; color: var(--text-muted); font-family: var(--mono);">Seq: #\${r.lastSeq}</div>
            <div style="font-size: 0.8rem; color: #94a3b8; overflow: hidden; text-overflow: ellipsis; white-space: nowrap;">\${r.lastMessageSnippet || 'Chưa có tin nhắn'}</div>
          </div>
        \`).join('');

        if (!activeRoomId && rooms.length > 0) selectRoom(rooms[0].id);
      } catch (err) {
        console.error(err);
      }
    }

    async function selectRoom(roomId) {
      activeRoomId = roomId;
      document.querySelectorAll('.room-item').forEach(el => el.classList.remove('active'));
      const activeItem = document.querySelector(\`[onclick="selectRoom('\${roomId}')"]\`);
      if (activeItem) activeItem.classList.add('active');

      try {
        const res = await fetch(\`/api/v1/chats/rooms/\${roomId}/messages?limit=50\`);
        if (!res.ok) throw new Error('Lỗi tải tin nhắn');
        const data = await res.json();
        const stream = document.getElementById('messageStream');

        if (!data.messages || data.messages.length === 0) {
          stream.innerHTML = '<div style="color: var(--text-muted); text-align: center; margin: auto;">Chưa có tin nhắn nào trong phòng này. Hãy gửi tin nhắn đầu tiên!</div>';
          return;
        }

        stream.innerHTML = data.messages.map(m => \`
          <div class="chat-bubble bubble-in">
            <div class="bubble-seq">Seq: #\${m.seq} | Từ: \${m.senderId}</div>
            <div>\${m.content}</div>
          </div>
        \`).join('');
        stream.scrollTop = stream.scrollHeight;
      } catch (err) {
        console.error(err);
      }
    }

    async function sendChatMessage() {
      if (!activeRoomId) return alert('Vui lòng chọn phòng chat');
      const input = document.getElementById('chatInput');
      const content = input.value.trim();
      if (!content) return;

      const clientMsgId = 'cmsg_' + Date.now() + '_' + Math.random().toString(36).substring(2, 7);

      try {
        const res = await fetch(\`/api/v1/chats/rooms/\${activeRoomId}/messages\`, {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ content, clientMsgId })
        });
        const data = await res.json();
        if (!res.ok) throw new Error(data.error?.message || 'Lỗi gửi tin');

        input.value = '';
        selectRoom(activeRoomId);
        loadChatRooms();
      } catch (err) {
        alert('❌ Lỗi: ' + err.message);
      }
    }

    // ==========================================
    // 6. CRAWLER & ALERT MONITORING (FR-CRAWL-08)
    // ==========================================
    async function loadCrawlerDashboard() {
      try {
        const token = localStorage.getItem('token') || '';
        const res = await fetch('/api/v1/admin/opportunities/crawler/dashboard', {
          headers: token ? { Authorization: 'Bearer ' + token } : {}
        });
        const data = await res.json();
        if (!res.ok) throw new Error(data.message || 'Lỗi tải dashboard crawler');

        const s = data.summary || {};
        document.getElementById('crawlFetched').innerText = s.totalFetched ?? 0;
        document.getElementById('crawlRejected').innerText = s.totalRejected ?? 0;
        document.getElementById('crawlMerged').innerText = s.totalMerged ?? 0;
        document.getElementById('crawlPublished').innerText = s.totalPublished ?? 0;
        document.getElementById('crawlErrors').innerText = s.totalErrors ?? 0;

        // Render sources
        const tbody = document.getElementById('crawlerSourcesTable');
        const sources = data.sources || [];
        if (sources.length === 0) {
          tbody.innerHTML = '<tr><td colspan="6" style="padding: 1rem; text-align: center; color: var(--text-muted);">Chưa có nguồn thu thập nào.</td></tr>';
        } else {
          tbody.innerHTML = sources.map(src => {
            const statusBadge = src.status === 'DEGRADED' 
              ? '<span class="badge" style="background: rgba(245, 158, 11, 0.2); color: #fbbf24; border: 1px solid rgba(245, 158, 11, 0.4);">⚠️ DEGRADED</span>'
              : (src.status === 'PAUSED' || !src.isActive
                ? '<span class="badge" style="background: rgba(148, 163, 184, 0.2); color: #94a3b8; border: 1px solid rgba(148, 163, 184, 0.4);">⏸️ PAUSED</span>'
                : '<span class="badge badge-green">✅ HEALTHY</span>');

            const isPaused = src.status === 'PAUSED' || !src.isActive;
            const toggleBtnText = isPaused ? '▶️ Bật lại' : '⏸️ Tắt nguồn';

            return \`
              <tr style="border-bottom: 1px solid rgba(255, 255, 255, 0.05);">
                <td style="padding: 0.75rem 0.6rem;">
                  <strong>\${src.name}</strong>
                  <div style="font-size: 0.75rem; color: var(--text-muted); word-break: break-all;">\${src.url}</div>
                  \${src.lastError ? \`<div style="font-size: 0.72rem; color: #f87171; margin-top: 0.2rem;">Lỗi gần nhất: \${src.lastError}</div>\` : ''}
                </td>
                <td style="padding: 0.6rem;"><span class="badge badge-blue">\${src.type}</span></td>
                <td style="padding: 0.6rem;">\${statusBadge}</td>
                <td style="padding: 0.6rem;">
                  <strong style="color: \${src.retryCount >= 3 ? '#f87171' : (src.retryCount > 0 ? '#fbbf24' : '#34d399')}">
                    \${src.retryCount || 0} / \${src.maxRetries || 3}
                  </strong>
                </td>
                <td style="padding: 0.6rem; font-size: 0.8rem;">
                  <span style="color: #60a5fa;">\${src.totalFetched || 0}</span> / 
                  <span style="color: #f87171;">\${src.totalRejected || 0}</span> / 
                  <span style="color: #c084fc;">\${src.totalMerged || 0}</span> / 
                  <span style="color: #34d399;">\${src.totalPublished || 0}</span>
                </td>
                <td style="padding: 0.6rem;">
                  <div style="display: flex; gap: 0.4rem; flex-wrap: wrap;">
                    <button class="btn btn-secondary btn-sm" onclick="toggleCrawlerSource('\${src.id}', \${isPaused})">
                      \${toggleBtnText}
                    </button>
                    <button class="btn btn-primary btn-sm" onclick="rerunCrawlerSource('\${src.id}')">
                      🔄 Chạy lại
                    </button>
                    <button class="btn btn-danger btn-sm" onclick="simulateSourceError('\${src.id}')" title="Thử nghiệm lỗi tăng retry count và chuyển sang DEGRADED">
                      ⚡ Test lỗi (3 nhịp)
                    </button>
                  </div>
                </td>
              </tr>
            \`;
          }).join('');
        }

        // Render Alert Logs
        const alertsBox = document.getElementById('crawlerAlertsBox');
        const alerts = data.recentAlerts || [];
        if (alerts.length === 0) {
          alertsBox.innerHTML = '<div style="color: #34d399;">✅ Chưa có cảnh báo lỗi nào phát sinh. Hệ thống hoạt động bình thường.</div>';
        } else {
          alertsBox.innerHTML = alerts.map(a => {
            const color = a.severity === 'CRITICAL' ? '#f87171' : (a.severity === 'WARNING' ? '#fbbf24' : '#60a5fa');
            const time = new Date(a.timestamp).toLocaleTimeString();
            return \`<div style="margin-bottom: 0.35rem; color: \${color};">[\${time}] [\${a.severity}] \${a.message}</div>\`;
          }).join('');
        }
      } catch (err) {
        console.error(err);
      }
    }

    async function toggleCrawlerSource(sourceId, enable) {
      try {
        const token = localStorage.getItem('token') || '';
        const res = await fetch(\`/api/v1/admin/opportunities/crawler/sources/\${sourceId}/toggle\`, {
          method: 'POST',
          headers: {
            'Content-Type': 'application/json',
            ...(token ? { Authorization: 'Bearer ' + token } : {})
          },
          body: JSON.stringify({ enabled: enable })
        });
        const data = await res.json();
        if (!res.ok) throw new Error(data.message || 'Lỗi cập nhật');
        loadCrawlerDashboard();
      } catch (err) {
        alert('❌ Lỗi: ' + err.message);
      }
    }

    async function rerunCrawlerSource(sourceId) {
      try {
        const token = localStorage.getItem('token') || '';
        const res = await fetch(\`/api/v1/admin/opportunities/crawler/sources/\${sourceId}/rerun\`, {
          method: 'POST',
          headers: {
            'Content-Type': 'application/json',
            ...(token ? { Authorization: 'Bearer ' + token } : {})
          }
        });
        const data = await res.json();
        if (!res.ok) throw new Error(data.message || 'Lỗi chạy lại');
        alert('✅ Đã kích hoạt chạy lại nguồn crawl thành công!');
        loadCrawlerDashboard();
      } catch (err) {
        alert('❌ Lỗi: ' + err.message);
      }
    }

    async function simulateSourceError(sourceId) {
      try {
        const token = localStorage.getItem('token') || '';
        const res = await fetch(\`/api/v1/admin/opportunities/crawler/sources/\${sourceId}/run\`, {
          method: 'POST',
          headers: {
            'Content-Type': 'application/json',
            ...(token ? { Authorization: 'Bearer ' + token } : {})
          },
          body: JSON.stringify({
            simulateFailure: true,
            errorMessage: 'Timeout 504 Gateway khi truy xuất nguồn crawl (Mô phỏng kiểm thử)'
          })
        });
        const data = await res.json();
        loadCrawlerDashboard();
      } catch (err) {
        alert('❌ Lỗi: ' + err.message);
      }
    }

    // ==========================================
    // 7. BO DASHBOARD & DEMO ANALYTICS (FR-ADM-03)
    // ==========================================
    async function loadBoDashboard() {
      try {
        const token = localStorage.getItem('token') || '';
        const res = await fetch('/api/v1/admin/opportunities/analytics/bo-dashboard', {
          headers: token ? { Authorization: 'Bearer ' + token } : {}
        });
        const data = await res.json();
        if (!res.ok) throw new Error(data.message || 'Lỗi tải dashboard BO');

        const b = data.breakdowns || {};
        if (b.applicationsVsExternalMarks) {
          document.getElementById('boAppCount').innerText = (b.applicationsVsExternalMarks.directApplicationsCount || 0) + ' hồ sơ In-App';
          document.getElementById('boExtMarkCount').innerText = (b.applicationsVsExternalMarks.externalMarksCount || 0) + ' lượt đánh dấu ngoài';
        }

        if (b.verifiedDemoCatalog) {
          document.getElementById('boTotalOpps').innerText = (b.verifiedDemoCatalog.totalOpportunities || 40) + ' cơ hội';
        }

        // Render BO Metrics Table
        const tbody = document.getElementById('boMetricsTable');
        const metrics = data.boMetrics || [];
        if (metrics.length === 0) {
          tbody.innerHTML = '<tr><td colspan="8" style="padding: 1rem; text-align: center; color: var(--text-muted);">Chưa có số liệu BO.</td></tr>';
        } else {
          tbody.innerHTML = metrics.map(m => \`
            <tr style="border-bottom: 1px solid rgba(255, 255, 255, 0.05);">
              <td style="padding: 0.65rem 0.6rem;"><span class="badge badge-purple">\${m.boCode}</span></td>
              <td style="padding: 0.6rem;">
                <strong>\${m.boTitle}</strong>
                <div style="font-size: 0.75rem; color: var(--text-muted);">\${m.metricName}</div>
                \${m.notes ? \`<div style="font-size: 0.72rem; color: #60a5fa; margin-top: 0.2rem;">\${m.notes}</div>\` : ''}
              </td>
              <td style="padding: 0.6rem; font-size: 0.8rem; color: var(--text-muted);">\${m.measurementPeriod}</td>
              <td style="padding: 0.6rem; font-size: 0.8rem;">\${m.denominatorName}</td>
              <td style="padding: 0.6rem; font-weight: 700;">\${m.numeratorValue} / \${m.denominatorValue}</td>
              <td style="padding: 0.6rem; font-size: 0.95rem; font-weight: 800; color: #34d399;">\${m.ratioPercentage}%</td>
              <td style="padding: 0.6rem; font-size: 0.8rem; color: var(--text-muted);">\${m.targetThreshold}</td>
              <td style="padding: 0.6rem;">
                <span class="badge badge-green">✅ ĐẠT</span>
              </td>
            </tr>
          \`).join('');
        }
      } catch (err) {
        console.error(err);
      }
    }

    // ==========================================
    // 5. HEALTH CHECK (F06) & EMAIL OTP CONSOLE
    // ==========================================
    function renderOtpResult(ok, title, data) {
      const consoleEl = document.getElementById('otpResultConsole');
      const badgeEl = document.getElementById('otpChannelBadge');
      const summaryEl = document.getElementById('otpDeliverySummary');
      consoleEl.innerText = title + '\\n' + JSON.stringify(data, null, 2);

      if (data && data.deliveryChannel) {
        if (data.deliveryChannel === 'SMTP') {
          badgeEl.className = 'badge badge-green';
          badgeEl.innerText = 'SMTP (Email thật)';
          summaryEl.innerText = '✅ Đã gửi email thật qua SMTP tới ' + (data.email || '') + ' (hết hạn sau ' + (data.expiresInSeconds || 300) + 's).';
        } else {
          badgeEl.className = 'badge badge-purple';
          badgeEl.innerText = data.deliveryChannel;
          summaryEl.innerText = 'ℹ️ Chế độ ' + data.deliveryChannel + (data.devOtpPreview ? ' — devOtpPreview: ' + data.devOtpPreview : '');
        }
      } else if (!ok) {
        badgeEl.className = 'badge badge-purple';
        badgeEl.innerText = 'Lỗi';
        summaryEl.innerText = '❌ ' + (data?.message || data?.error?.message || 'Thao tác thất bại');
      } else {
        summaryEl.innerText = '✅ ' + title;
      }
    }

    async function postAuthJson(url, payload, title) {
      try {
        const res = await fetch(url, {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify(payload)
        });
        const data = await res.json();
        renderOtpResult(res.ok, title + ' (HTTP ' + res.status + ')', data);
      } catch (err) {
        renderOtpResult(false, title, { message: err.message });
      }
    }

    function portalSendOtp() {
      const email = document.getElementById('otpEmailInput').value.trim();
      const purpose = document.getElementById('otpPurposeSelect').value;
      if (!email) { alert('Vui lòng nhập email'); return; }
      postAuthJson('/api/v1/auth/send-otp', { email, purpose }, 'POST /api/v1/auth/send-otp');
    }

    function portalVerifyOtp() {
      const email = document.getElementById('otpEmailInput').value.trim();
      const purpose = document.getElementById('otpPurposeSelect').value;
      const otpCode = document.getElementById('otpVerifyCodeInput').value.trim();
      if (!email || !otpCode) { alert('Vui lòng nhập email và mã OTP'); return; }
      postAuthJson('/api/v1/auth/verify-otp', { email, otpCode, purpose }, 'POST /api/v1/auth/verify-otp');
    }

    function portalForgotPassword() {
      const email = document.getElementById('forgotEmailInput').value.trim();
      if (!email) { alert('Vui lòng nhập email tài khoản'); return; }
      postAuthJson('/api/v1/auth/forgot-password', { email }, 'POST /api/v1/auth/forgot-password');
    }

    function portalResetPassword() {
      const email = document.getElementById('forgotEmailInput').value.trim();
      const otpCode = document.getElementById('resetOtpCodeInput').value.trim();
      const newPassword = document.getElementById('resetNewPasswordInput').value;
      if (!email || !otpCode || !newPassword) { alert('Vui lòng nhập đủ email, OTP và mật khẩu mới'); return; }
      postAuthJson('/api/v1/auth/reset-password', { email, otpCode, newPassword }, 'POST /api/v1/auth/reset-password');
    }

    // ==========================================
    // 8. WALLET & PAYOS TEST CONSOLE
    // ==========================================
    let currentTopupOrderId = '';

    function formatVnd(n) {
      return Number(n || 0).toLocaleString('vi-VN') + ' đ';
    }

    function setWalletLog(title, data) {
      document.getElementById('walletConsole').innerText = title + '\\n' + JSON.stringify(data, null, 2);
    }

    function renderOrderPreview(order) {
      const box = document.getElementById('walletOrderPreview');
      box.replaceChildren();
      if (!order || !order.orderId) {
        box.textContent = 'Chưa có thông tin đơn.';
        return;
      }
      currentTopupOrderId = order.orderId;

      const header = document.createElement('div');
      header.style.marginBottom = '0.6rem';
      header.textContent = 'Đơn #' + (order.orderCode || '') + ' (' + order.orderId + ') — Trạng thái: ' + order.status + ' — ' + formatVnd(order.amountVnd);
      box.appendChild(header);

      if (order.qrCode) {
        if (/^https?:\/\//i.test(order.qrCode)) {
          const img = document.createElement('img');
          img.src = order.qrCode;
          img.alt = 'VietQR';
          img.style.width = '180px';
          img.style.height = '180px';
          img.style.borderRadius = '8px';
          img.style.background = '#fff';
          img.style.display = 'block';
          img.style.marginBottom = '0.6rem';
          box.appendChild(img);
        } else {
          const qrText = document.createElement('div');
          qrText.style.fontFamily = 'var(--mono)';
          qrText.style.fontSize = '0.72rem';
          qrText.style.wordBreak = 'break-all';
          qrText.style.padding = '0.5rem';
          qrText.style.background = 'rgba(0,0,0,0.35)';
          qrText.style.borderRadius = '6px';
          qrText.style.marginBottom = '0.6rem';
          qrText.textContent = 'Chuỗi QR PayOS (EMVCo): ' + order.qrCode;
          box.appendChild(qrText);
        }
      }

      if (order.checkoutUrl) {
        const link = document.createElement('a');
        link.href = order.checkoutUrl;
        link.target = '_blank';
        link.rel = 'noopener noreferrer';
        link.className = 'btn btn-sm';
        link.textContent = '🔗 Mở Checkout URL PayOS';
        box.appendChild(link);
      }
    }

    async function portalWalletDemoLogin() {
      try {
        const res = await fetch('/api/v1/auth/login', {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ email: 'student@scholink.edu.vn', password: 'Student@2026' })
        });
        const data = await res.json();
        if (!res.ok) throw new Error(data?.message || data?.error?.message || 'Đăng nhập thất bại');
        currentAuthToken = data.accessToken;
        localStorage.setItem('token', currentAuthToken);
        const badge = document.getElementById('portalWalletUserBadge');
        badge.className = 'badge badge-green';
        badge.innerText = data.user?.email || 'Đã đăng nhập';
        setWalletLog('Đăng nhập Student Demo OK', { user: data.user });
        portalLoadWallet();
      } catch (err) {
        setWalletLog('Lỗi đăng nhập', { message: err.message });
      }
    }

    function getWalletToken() {
      return currentAuthToken || localStorage.getItem('token') || '';
    }

    async function portalLoadWallet() {
      const token = getWalletToken();
      if (!token) {
        document.getElementById('portalWalletUserBadge').innerText = 'Chưa đăng nhập';
        return;
      }
      try {
        const res = await fetch('/api/v1/wallet', { headers: { Authorization: 'Bearer ' + token } });
        const data = await res.json();
        if (!res.ok) throw new Error(data?.message || data?.error?.message || 'Không thể tải ví');
        document.getElementById('portalWalletBalance').innerText = formatVnd(data.balanceVnd);
        document.getElementById('portalWalletHeld').innerText = formatVnd(data.heldVnd);
        document.getElementById('portalWalletAvailable').innerText = formatVnd(data.availableVnd);
      } catch (err) {
        setWalletLog('GET /api/v1/wallet lỗi', { message: err.message });
      }
    }

    async function portalCreateTopup() {
      const token = getWalletToken();
      if (!token) { alert('Hãy bấm "Đăng nhập nhanh Student Demo" trước.'); return; }
      const amountVnd = Number(document.getElementById('walletTopupAmount').value || 50000);
      const provider = document.getElementById('walletTopupProvider').value;
      const idemKey = 'portal_topup_' + Date.now();
      try {
        const res = await fetch('/api/v1/payments/topups', {
          method: 'POST',
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer ' + token,
            'Idempotency-Key': idemKey
          },
          body: JSON.stringify({ amountVnd, provider })
        });
        const data = await res.json();
        setWalletLog('POST /api/v1/payments/topups (' + res.status + ')', data);
        if (res.ok) renderOrderPreview(data);
      } catch (err) {
        setWalletLog('Tạo đơn nạp lỗi', { message: err.message });
      }
    }

    async function portalCheckOrderStatus() {
      const token = getWalletToken();
      if (!token || !currentTopupOrderId) { alert('Cần đăng nhập và có orderId trước.'); return; }
      const res = await fetch('/api/v1/payments/orders/' + encodeURIComponent(currentTopupOrderId) + '/status', {
        headers: { Authorization: 'Bearer ' + token }
      });
      const data = await res.json();
      setWalletLog('GET .../status (' + res.status + ')', data);
      if (res.ok) {
        renderOrderPreview(data);
        if (data.status === 'SUCCEEDED') portalLoadWallet();
      }
    }

    async function portalReconcileOrder() {
      const token = getWalletToken();
      if (!token || !currentTopupOrderId) { alert('Cần đăng nhập và có orderId trước.'); return; }
      const res = await fetch('/api/v1/payments/orders/' + encodeURIComponent(currentTopupOrderId) + '/reconcile', {
        method: 'POST',
        headers: { Authorization: 'Bearer ' + token }
      });
      const data = await res.json();
      setWalletLog('POST .../reconcile (' + res.status + ')', data);
      if (res.ok) {
        renderOrderPreview(data);
        if (data.status === 'SUCCEEDED') portalLoadWallet();
      }
    }

    async function portalSimulateTopup() {
      const token = getWalletToken();
      if (!token || !currentTopupOrderId) { alert('Cần đăng nhập và có orderId trước.'); return; }
      const res = await fetch('/api/v1/payments/orders/' + encodeURIComponent(currentTopupOrderId) + '/simulate-success', {
        method: 'POST',
        headers: { Authorization: 'Bearer ' + token }
      });
      const data = await res.json();
      setWalletLog('POST .../simulate-success (' + res.status + ')', data);
      if (res.ok) portalLoadWallet();
    }

    async function portalPurchaseSku() {
      const token = getWalletToken();
      if (!token) { alert('Hãy đăng nhập trước.'); return; }
      const skuCode = document.getElementById('walletSkuSelect').value;
      const res = await fetch('/api/v1/wallet/purchases', {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer ' + token,
          'Idempotency-Key': 'portal_pur_' + Date.now()
        },
        body: JSON.stringify({ skuCode })
      });
      const data = await res.json();
      setWalletLog('POST /api/v1/wallet/purchases (' + res.status + ')', data);
      if (res.ok) portalLoadWallet();
    }

    async function checkHealth() {
      try {
        const res = await fetch('/health');
        const data = await res.json();
        document.getElementById('healthConsole').innerText = JSON.stringify(data, null, 2);
      } catch (err) {
        document.getElementById('healthConsole').innerText = 'Lỗi kết nối Gateway: ' + err.message;
      }
    }

    // Init
    const initialHash = (window.location.hash || '').replace('#', '');
    if (initialHash && document.getElementById('tab-' + initialHash)) {
      const matchingBtn = Array.from(document.querySelectorAll('.nav-btn')).find((b) =>
        (b.getAttribute('onclick') || '').includes("'" + initialHash + "'")
      );
      switchTab(initialHash, matchingBtn || null);
    } else {
      loadOrganizations();
    }
  </script>
</body>
</html>`;
  }
}
