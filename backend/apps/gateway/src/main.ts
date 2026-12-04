import { NestFactory } from '@nestjs/core';
import { Logger } from '@nestjs/common';
import { json, urlencoded } from 'express';
import { GatewayModule } from './gateway.module';
import { configureGatewaySwagger, isGatewaySwaggerEnabled } from './gateway-swagger';
import { GlobalExceptionFilter, CorrelationIdInterceptor } from '@shared';

async function bootstrap() {
  const logger = new Logger('ScholinkApiGateway');
  const app = await NestFactory.create(GatewayModule);

  const trustProxy = process.env.TRUST_PROXY;
  if (trustProxy !== undefined && trustProxy !== '') {
    const asNumber = Number(trustProxy);
    app
      .getHttpAdapter()
      .getInstance()
      .set('trust proxy', Number.isInteger(asNumber) ? asNumber : trustProxy);
  }

  app.use(json({ limit: '15mb' }));
  app.use(urlencoded({ extended: true, limit: '15mb' }));

  const production = process.env.NODE_ENV === 'production';
  const allowedOrigins = (process.env.CORS_ORIGINS ?? '')
    .split(',')
    .map((origin) => origin.trim())
    .filter(Boolean);
  app.enableCors({
    origin: production ? allowedOrigins : true,
    methods: 'GET,HEAD,PUT,PATCH,POST,DELETE,OPTIONS',
    credentials: true,
  });

  app.useGlobalInterceptors(new CorrelationIdInterceptor());
  app.useGlobalFilters(new GlobalExceptionFilter());
  app.enableShutdownHooks();

  if (isGatewaySwaggerEnabled(process.env)) {
    configureGatewaySwagger(app, !production);
    logger.log('Gateway Swagger UI: /docs');
  }

  const port = process.env.GATEWAY_PORT || 3000;
  const host = process.env.GATEWAY_HOST;
  if (host) {
    await app.listen(port, host);
  } else {
    await app.listen(port);
  }
  logger.log(`🚀 Scholink API Gateway running on: http://localhost:${port}`);
}

bootstrap();
