import { Test } from '@nestjs/testing';
import { JwtAuthGuard, RolesGuard } from '@shared';
import { GatewayBillingController } from './controllers/gateway-billing.controller';
import { GatewayChatController } from './controllers/gateway-chat.controller';
import { GatewayTeamController } from './controllers/gateway-team.controller';
import { createGatewayOpenApiDocument, isGatewaySwaggerEnabled } from './gateway-swagger';

describe('Gateway Swagger', () => {
  it('requires opt-in in production', () => {
    expect(isGatewaySwaggerEnabled({ NODE_ENV: 'production' })).toBe(false);
    expect(isGatewaySwaggerEnabled({ NODE_ENV: 'production', SWAGGER_ENABLED: 'true' })).toBe(true);
    expect(isGatewaySwaggerEnabled({ NODE_ENV: 'development' })).toBe(true);
  });

  it('provides request examples for proxied controller bodies', async () => {
    const module = await Test.createTestingModule({
      controllers: [GatewayBillingController, GatewayChatController, GatewayTeamController],
    })
      .overrideGuard(JwtAuthGuard)
      .useValue({ canActivate: () => true })
      .overrideGuard(RolesGuard)
      .useValue({ canActivate: () => true })
      .compile();
    const app = module.createNestApplication();
    try {
      const document = createGatewayOpenApiDocument(app);
      expect(document.paths['/api/v1/teams'].post?.requestBody).toMatchObject({
        content: { 'application/json': { schema: { example: { name: expect.any(String) } } } },
      });
      expect(document.paths['/api/v1/payments/topups'].post?.requestBody).toMatchObject({
        content: { 'application/json': { schema: { example: { amountVnd: expect.any(Number) } } } },
      });
      expect(document.paths['/api/v1/chats/rooms/{id}/messages'].post?.requestBody).toMatchObject({
        content: { 'application/json': { schema: { example: { content: expect.any(String) } } } },
      });
    } finally {
      await app.close();
    }
  });
});
