/**
 * Environment Variable Validator
 *
 * Validates required environment variables at application startup.
 * Prevents the app from running with missing or invalid configuration.
 */

interface EnvConfig {
  // Database
  DATABASE_URL: string;
  DIRECT_DATABASE_URL?: string; // Non-pooled connection for PG LISTEN/NOTIFY (Neon substrate)

  // Redis
  REDIS_URL: string;

  // Server
  PORT: string;
  NODE_ENV: 'development' | 'staging' | 'production';

  // API Keys
  OPENAI_API_KEY: string;

  // Storage
  STORAGE_TYPE: 'local' | 's3';
  STORAGE_LOCAL_PATH?: string;
  S3_ENDPOINT?: string;
  AWS_REGION?: string;
  AWS_ACCESS_KEY_ID?: string;
  AWS_SECRET_ACCESS_KEY?: string;
  S3_BUCKET_NAME?: string;

  // JWT
  JWT_SECRET: string;
  JWT_EXPIRES_IN: string;

  // CORS
  FRONTEND_URL: string;
}

/**
 * Required environment variables that must be present
 */
const REQUIRED_VARS = [
  'DATABASE_URL',
  'PORT',
  'NODE_ENV',
  'STORAGE_TYPE',
  'JWT_SECRET',
  'JWT_EXPIRES_IN',
  'FRONTEND_URL'
];

// Optional vars — app starts without them, features degrade gracefully
// REDIS_URL: needed for BullMQ analysis queue, cache. CRUD API works without it.
// OPENAI_API_KEY: needed for AI analysis. Pre-seeded data works without it.

/**
 * Weak/default values that should never be used in production
 */
const FORBIDDEN_PRODUCTION_VALUES: Record<string, string[]> = {
  JWT_SECRET: [
    'your_jwt_secret_change_this_in_production',
    'secret',
    'changeme',
    'default',
    'generate-strong-random-secret-minimum-32-characters'
  ],
  OPENAI_API_KEY: [
    'your_openai_api_key_here',
    'sk-your-actual-openai-api-key-here'
  ],
  DATABASE_URL: [
    'subscore_dev_password'  // Check if password contains this weak value
  ]
};

/**
 * Validates all required environment variables are present
 * @throws Error if validation fails
 */
export function validateEnv(): EnvConfig {
  const errors: string[] = [];

  // Check for required variables
  for (const varName of REQUIRED_VARS) {
    const value = process.env[varName];

    if (!value || value.trim() === '') {
      errors.push(`Missing required environment variable: ${varName}`);
      continue;
    }

    // Check for forbidden values in production
    if (process.env.NODE_ENV === 'production') {
      const forbiddenValues = FORBIDDEN_PRODUCTION_VALUES[varName];
      if (forbiddenValues) {
        for (const forbidden of forbiddenValues) {
          if (value.includes(forbidden)) {
            errors.push(
              `${varName} contains default/weak value. ` +
              `This is not allowed in production. Please update to a secure value.`
            );
          }
        }
      }

      // Additional production-specific checks
      if (varName === 'JWT_SECRET' && value.length < 32) {
        errors.push(
          'JWT_SECRET must be at least 32 characters long in production. ' +
          'Generate a strong secret with: openssl rand -base64 64'
        );
      }

      if (varName === 'DATABASE_URL' && value.includes('localhost')) {
        errors.push(
          'DATABASE_URL should not use localhost in production. ' +
          'Use a managed database service (RDS, Azure PostgreSQL, etc.)'
        );
      }

      if (varName === 'FRONTEND_URL' && value.includes('localhost')) {
        errors.push(
          'FRONTEND_URL should not use localhost in production. ' +
          'Use your actual production domain.'
        );
      }

      if (varName === 'REDIS_URL' && value.includes('localhost')) {
        errors.push(
          'REDIS_URL should not use localhost in production. ' +
          'Use a managed Redis service.'
        );
      }
    }
  }

  // Check storage-specific requirements
  const storageType = process.env.STORAGE_TYPE;
  if (storageType === 's3') {
    const s3RequiredVars = [
      'AWS_ACCESS_KEY_ID',
      'AWS_SECRET_ACCESS_KEY',
      'S3_BUCKET_NAME'
    ];

    // AWS_REGION is required unless S3_ENDPOINT is set (R2 uses region="auto")
    if (!process.env.S3_ENDPOINT) {
      s3RequiredVars.push('AWS_REGION');
    }

    for (const varName of s3RequiredVars) {
      if (!process.env[varName]) {
        errors.push(
          `Missing required environment variable for S3 storage: ${varName}`
        );
      }
    }
  } else if (storageType === 'local') {
    if (!process.env.STORAGE_LOCAL_PATH) {
      errors.push('STORAGE_LOCAL_PATH is required when STORAGE_TYPE is "local"');
    }
  }

  // Validate NODE_ENV value
  const validEnvs = ['development', 'staging', 'production'];
  if (process.env.NODE_ENV && !validEnvs.includes(process.env.NODE_ENV)) {
    errors.push(
      `NODE_ENV must be one of: ${validEnvs.join(', ')}. ` +
      `Got: ${process.env.NODE_ENV}`
    );
  }

  // Validate STORAGE_TYPE value
  if (storageType && !['local', 's3'].includes(storageType)) {
    errors.push(
      `STORAGE_TYPE must be either "local" or "s3". Got: ${storageType}`
    );
  }

  // If there are any errors, throw with detailed message
  if (errors.length > 0) {
    const errorMessage = [
      '\n' + '='.repeat(80),
      'ENVIRONMENT VARIABLE VALIDATION FAILED',
      '='.repeat(80),
      '',
      ...errors.map((err, idx) => `${idx + 1}. ${err}`),
      '',
      'Please check your .env file and ensure all required variables are set.',
      'See .env.template for reference.',
      '='.repeat(80) + '\n'
    ].join('\n');

    throw new Error(errorMessage);
  }

  // Warn if substrate won't work through pooler
  if (process.env.NODE_ENV === 'production' && !process.env.DIRECT_DATABASE_URL) {
    console.warn(
      '[ENV] DIRECT_DATABASE_URL not set. Substrate PG LISTEN/NOTIFY will use ' +
      'DATABASE_URL, which may not work through a connection pooler (Neon, Supabase).'
    );
  }

  // Return typed config (TypeScript will enforce all required fields are present)
  return {
    DATABASE_URL: process.env.DATABASE_URL!,
    DIRECT_DATABASE_URL: process.env.DIRECT_DATABASE_URL,
    REDIS_URL: process.env.REDIS_URL!,
    PORT: process.env.PORT!,
    NODE_ENV: process.env.NODE_ENV as 'development' | 'staging' | 'production',
    OPENAI_API_KEY: process.env.OPENAI_API_KEY!,
    STORAGE_TYPE: process.env.STORAGE_TYPE as 'local' | 's3',
    STORAGE_LOCAL_PATH: process.env.STORAGE_LOCAL_PATH,
    S3_ENDPOINT: process.env.S3_ENDPOINT,
    AWS_REGION: process.env.AWS_REGION,
    AWS_ACCESS_KEY_ID: process.env.AWS_ACCESS_KEY_ID,
    AWS_SECRET_ACCESS_KEY: process.env.AWS_SECRET_ACCESS_KEY,
    S3_BUCKET_NAME: process.env.S3_BUCKET_NAME,
    JWT_SECRET: process.env.JWT_SECRET!,
    JWT_EXPIRES_IN: process.env.JWT_EXPIRES_IN!,
    FRONTEND_URL: process.env.FRONTEND_URL!
  };
}

/**
 * Prints environment configuration summary (safe - no secrets)
 */
export function printEnvSummary(config: EnvConfig): void {
  console.log('\n' + '='.repeat(80));
  console.log('ENVIRONMENT CONFIGURATION');
  console.log('='.repeat(80));
  console.log(`Node Environment: ${config.NODE_ENV}`);
  console.log(`Server Port: ${config.PORT}`);
  console.log(`Storage Type: ${config.STORAGE_TYPE}${config.S3_ENDPOINT ? ' (custom endpoint)' : ''}`);
  console.log(`Frontend URL: ${config.FRONTEND_URL}`);
  console.log(`Database: ${config.DATABASE_URL.includes('localhost') ? 'Local' : 'Remote'}${config.DATABASE_URL.includes('neon.tech') ? ' (Neon)' : ''}`);
  console.log(`Substrate PG: ${config.DIRECT_DATABASE_URL ? 'Direct connection configured' : 'Using pooled (LISTEN/NOTIFY may not work)'}`);
  console.log(`Redis: ${config.REDIS_URL.includes('localhost') ? 'Local' : 'Remote'}${config.REDIS_URL.startsWith('rediss://') ? ' (TLS)' : ''}`);
  console.log(`OpenAI API: ${config.OPENAI_API_KEY ? 'Configured' : 'Missing'}`);
  console.log(`JWT Secret: ${config.JWT_SECRET.length} characters`);
  console.log('='.repeat(80) + '\n');
}
