/**
 * Substrate Events Routes
 * SSE endpoint for real-time event streaming
 */

import { Router } from 'express';
import type { Request, Response, NextFunction } from 'express';
import { authService } from '../../services/auth/authService';
import { streamEvents } from './eventsController';

const router = Router();

/**
 * SSE auth middleware — accepts token via query param or Authorization header.
 * EventSource API can't set custom headers, so SSE endpoints must accept
 * the token as ?token=xxx for browser compatibility.
 */
function sseAuth(req: Request, res: Response, next: NextFunction) {
  try {
    const token =
      authService.extractTokenFromHeader(req.headers.authorization) ||
      (typeof req.query.token === 'string' ? req.query.token : null) ||
      authService.extractTokenFromCookie(req.cookies);

    if (!token) {
      return res.status(401).json({ success: false, error: 'Authentication required' });
    }

    req.user = authService.verifyToken(token);
    next();
  } catch {
    return res.status(401).json({ success: false, error: 'Invalid token' });
  }
}

// GET /api/events/stream — SSE endpoint (auth via header, query, or cookie)
router.get('/stream', sseAuth, streamEvents);

export default router;
