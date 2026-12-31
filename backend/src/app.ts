import express from "express";
import cors from "cors";
import helmet from "helmet";
import cookieParser from "cookie-parser";
import { initializeSentry, sentryErrorHandler } from "./config/sentry";
import { generalLimiter } from "./middleware/rateLimiter";
import { correlationIdMiddleware } from "./middleware/correlationId";
import { errorHandler, notFoundHandler } from "./middleware/errorHandler";
import healthRouter from "./api/health";
import authRouter from "./api/auth/routes";
import contractsRouter from "./api/contracts/routes";
import jobsRouter from "./api/jobs/routes";
import analysisRouter from "./api/analyses/routes";
import adminRouter from "./api/admin/routes";
import conversationRouter from "./api/conversation";
import eventsRouter from "./api/events/routes";

const app = express();

// Initialize Sentry FIRST (before any other middleware)
initializeSentry(app);

// Trust proxy for accurate client IP behind Render/load balancers
// Required for rate limiting to work correctly
app.set("trust proxy", 1);

// Health check route BEFORE CORS (for external monitoring tools)
app.use("/api/health", healthRouter);

// Correlation ID Middleware (first, to track all requests)
app.use(correlationIdMiddleware);

// Security Middleware
// Helmet: Sets various HTTP headers for security
app.use(
  helmet({
    contentSecurityPolicy: {
      directives: {
        defaultSrc: ["'self'"],
        styleSrc: ["'self'", "'unsafe-inline'"],
        scriptSrc: ["'self'"],
        imgSrc: ["'self'", "data:", "https:"],
      },
    },
    hsts: {
      maxAge: 31536000, // 1 year in seconds
      includeSubDomains: true,
      preload: true,
    },
  }),
);

// CORS: Allow requests from configured frontend URL and local development
const PRODUCTION_DOMAIN =
  process.env.PRODUCTION_DOMAIN || "subscore-app.vercel.app";
const VERCEL_PROJECT_PREFIX = process.env.VERCEL_PROJECT_PREFIX || "subscore";

const allowedOrigins = [
  process.env.FRONTEND_URL || "http://localhost:3000",
  "http://localhost:3000", // Local development
  "http://localhost:3001", // Local development (alternate port)
  `https://${PRODUCTION_DOMAIN}`, // Production deployment
].filter(Boolean);

app.use(
  cors({
    origin: (origin, callback) => {
      // Allow requests with no origin (like mobile apps or curl)
      // In production, consider restricting this based on your use case
      if (!origin) {
        // Only allow no-origin in development or for server-to-server requests
        if (
          process.env.NODE_ENV === "development" ||
          process.env.ALLOW_NO_ORIGIN === "true"
        ) {
          return callback(null, true);
        }
        return callback(new Error("Origin required"));
      }

      // Check explicit allowlist
      if (allowedOrigins.includes(origin)) {
        return callback(null, true);
      }

      // Allow Vercel preview deployments for this project only
      // Pattern: project-name-*.vercel.app or project-name.vercel.app
      const vercelPattern = new RegExp(
        `^https://${VERCEL_PROJECT_PREFIX}(-[a-z0-9]+)*\\.vercel\\.app$`,
      );
      if (vercelPattern.test(origin)) {
        return callback(null, true);
      }

      console.warn(`[CORS] Blocked request from origin: ${origin}`);
      callback(new Error("Not allowed by CORS"));
    },
    credentials: true,
    methods: ["GET", "POST", "PUT", "DELETE", "PATCH"],
    allowedHeaders: ["Content-Type", "Authorization"],
    maxAge: 86400, // Cache preflight requests for 24 hours
  }),
);

// Rate Limiting: General rate limiter for all API endpoints
app.use("/api/", generalLimiter);

// Body Parsing Middleware
// Keep JSON bodies small to guard against abuse
app.use(express.json({ limit: "1mb" }));
app.use(express.urlencoded({ extended: true, limit: "1mb" }));
app.use(cookieParser());

// Routes (health route is registered before CORS above)
app.use("/api/auth", authRouter);
app.use("/api/contracts", contractsRouter);
app.use("/api/jobs", jobsRouter); // Job status and queue metrics
app.use("/api", analysisRouter); // Analyses and clauses routes
app.use("/api/admin", adminRouter); // Admin routes (requires admin role)
app.use("/api/conversation", conversationRouter); // AI conversation routes
app.use("/api/events", eventsRouter); // Substrate SSE event stream

// 404 Handler (must be after all routes)
app.use(notFoundHandler);

// Sentry Error Handler (must be before other error handlers)
app.use(sentryErrorHandler());

// Global Error Handler (must be last middleware)
app.use(errorHandler);

export default app;
