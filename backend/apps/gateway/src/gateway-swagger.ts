import { INestApplication } from '@nestjs/common';
import { DocumentBuilder, SwaggerModule } from '@nestjs/swagger';

export function isGatewaySwaggerEnabled(env: NodeJS.ProcessEnv): boolean {
  return env.SWAGGER_ENABLED === undefined
    ? env.NODE_ENV !== 'production'
    : env.SWAGGER_ENABLED === 'true';
}

export function createGatewayOpenApiDocument(app: INestApplication) {
  const config = new DocumentBuilder()
    .setTitle('Scholink Microservices API Gateway')
    .setDescription(
      'Sửa dữ liệu mẫu rồi nhấn Execute. Với API cần đăng nhập, lấy accessToken từ Auth rồi dán vào Authorize. Thay ID mẫu bằng ID trả về từ API trước đó.',
    )
    .setVersion('3.2')
    .addBearerAuth()
    .addTag('Gateway Health', 'Kiểm tra trạng thái Gateway và microservices')
    .addTag('Auth (Identity Service)', 'Đăng ký, đăng nhập, phân quyền, refresh token')
    .addTag('Profile & Passport (Identity Service)', 'Hồ sơ Passport, độ hoàn thiện, Consent snapshot')
    .addTag('Opportunity Catalog (Opportunity Service)', 'Danh mục học bổng, cuộc thi và bộ lọc')
    .addTag('Application (Opportunity Service)', 'Nộp hồ sơ ứng tuyển, rút hồ sơ, quản lý trạng thái')
    .addTag('Team & Collaboration (Collaboration Service)', 'Tạo đội thi, tìm đồng đội Team-Up, gia nhập đội')
    .addTag('Chat & Messages (Collaboration Service)', 'Phòng chat đội thi, tin nhắn trực tiếp')
    .addTag('Wallet & Billing (Billing Service)', 'Ví VND, nạp tiền, mua gói Plus/Boost')
    .addTag('Notifications (Notification Service)', 'Thông báo trong ứng dụng, nhắc hạn deadline')
    .build();

  return SwaggerModule.createDocument(app, config);
}

export function configureGatewaySwagger(app: INestApplication, persistAuthorization: boolean) {
  SwaggerModule.setup('docs', app, createGatewayOpenApiDocument(app), {
    swaggerOptions: { persistAuthorization, tryItOutEnabled: true },
  });
}
