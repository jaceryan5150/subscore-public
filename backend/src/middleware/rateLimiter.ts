/**
 * Rate Limiting Middleware
 *
 * Prevents brute force attacks and API abuse by limiting the number of requests
 * from a single IP address within a time window.
 */

import rateLimit from "express-rate-limit";

/**
 * General API rate limiter
 * Applies to all API endpoints
 */
export const generalLimiter = rateLimit({
  windowMs: 15 * 60 * 1000, // 15 minutes
  max: 1000, // Limit each IP to 1000 requests per windowMs (increased for testing)
  message: {
    error: "Too many requests from this IP, please try again later.",
    retryAfter: "15 minutes",
  },
  standardHeaders: true, // Return rate limit info in `RateLimit-*` headers
  legacyHeaders: false, // Disable the `X-RateLimit-*` headers
  // Skip rate limiting for certain IPs (e.g., health checks from load balancers)
  skip: (_req) => {
    // Add your load balancer or health check IPs here
    // return _req.ip === '127.0.0.1';
    return false;
  },
});

/**
 * Strict rate limiter for authentication endpoints
 * Prevents brute force password attacks
 */
export const authLimiter = rateLimit({
  windowMs: 15 * 60 * 1000, // 15 minutes
  max: 5, // Limit each IP to 5 login attempts per windowMs
  message: {
    error:
      "Too many login attempts from this IP, please try again after 15 minutes.",
    retryAfter: "15 minutes",
  },
  standardHeaders: true,
  legacyHeaders: false,
  // Skip successful requests (only count failed login attempts)
  skipSuccessfulRequests: true,
});

/**
 * Rate limiter for contract uploads
 * Prevents abuse of file upload functionality
 */
export const uploadLimiter = rateLimit({
  windowMs: 60 * 60 * 1000, // 1 hour
  max: 50, // Limit each IP to 50 uploads per hour (increased for testing)
  message: {
    error: "Too many file uploads from this IP, please try again later.",
    retryAfter: "1 hour",
  },
  standardHeaders: true,
  legacyHeaders: false,
});

/**
 * Rate limiter for analysis endpoints
 * Prevents abuse of expensive LLM operations
 */
export const analysisLimiter = rateLimit({
  windowMs: 60 * 60 * 1000, // 1 hour
  max: 100, // Limit each IP to 100 analyses per hour (increased for testing)
  message: {
    error: "Too many analysis requests from this IP, please try again later.",
    retryAfter: "1 hour",
  },
  standardHeaders: true,
  legacyHeaders: false,
});
