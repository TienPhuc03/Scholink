import { z } from 'zod';

const EXAMPLE_SECRETS = new Set([
  'scholink-super-secret-jwt-key-minimum-32-chars-long!',
  'scholink-pii-secret-encryption-key-32ch!',
]);

const secretStringSchema = (name: string) =>
  z
    .string({
      error: (issue) =>
        issue.input === undefined
          ? `Biến môi trường ${name} là bắt buộc (không được để trống)`
          : undefined,
    })
    .min(32, `Biến môi trường ${name} phải có độ dài tối thiểu 32 ký tự`)
    .refine(
      (val) => !val.startsWith('<REPLACE_') && !val.toLowerCase().startsWith('replace_with_'),
      `Biến môi trường ${name} đang chứa giá trị mẫu (placeholder) chưa được cấu hình thực tế`,
    )
    .refine(
      (val) => !EXAMPLE_SECRETS.has(val.trim()),
      `Biến môi trường ${name} đang dùng giá trị mẫu từ .env.example, vui lòng thay bằng secret riêng`,
    );

export const EnvSchema = z.object({
  NODE_ENV: z.enum(['development', 'test', 'staging', 'production']).default('development'),
  GATEWAY_PORT: z.coerce.number().int().positive().default(3000),
  IDENTITY_GRPC_URL: z.string().min(3).default('localhost:50051'),
  OPPORTUNITY_GRPC_URL: z.string().min(3).default('localhost:50052'),
  COLLABORATION_GRPC_URL: z.string().min(3).default('localhost:50053'),
  BILLING_GRPC_URL: z.string().min(3).default('localhost:50054'),
  NOTIFICATION_GRPC_URL: z.string().min(3).default('localhost:50055'),
  MONGODB_URI: z.string().min(10, 'MONGODB_URI không hợp lệ').default('mongodb://localhost:27017'),
  REDIS_HOST: z.string().min(1).default('localhost'),
  REDIS_PORT: z.coerce.number().int().positive().default(6379),
  JWT_SECRET: secretStringSchema('JWT_SECRET'),
  JWT_EXPIRES_IN: z.string().default('15m'),
  JWT_REFRESH_EXPIRES_IN: z.string().default('7d'),
  ENCRYPTION_KEY: secretStringSchema('ENCRYPTION_KEY'),
}).passthrough(); // Giữ các biến riêng của từng service (DB name, URL nội bộ...).

export type ValidatedEnv = z.infer<typeof EnvSchema>;

/** Mọi service ký/kiểm JWT đều dừng khởi động nếu thiếu secret hợp lệ, không có giá trị mặc định. */
export function requireJwtSecret(value: string | undefined): string {
  const parsed = secretStringSchema('JWT_SECRET').safeParse(value);
  if (!parsed.success) {
    throw new Error(`Khởi động thất bại: ${parsed.error.issues[0].message}`);
  }
  return parsed.data;
}

export function validateEnv(config: Record<string, unknown>): ValidatedEnv {
  const parsed = EnvSchema.safeParse(config);
  if (!parsed.success) {
    const formattedErrors = parsed.error.issues
      .map((err) => `[${err.path.join('.')}] ${err.message}`)
      .join('; ');
    throw new Error(`Khởi động thất bại do cấu hình môi trường (.env) không hợp lệ: ${formattedErrors}`);
  }
  return Object.freeze(parsed.data);
}
