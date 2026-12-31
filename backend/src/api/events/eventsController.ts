/**
 * Substrate SSE Controller — Real-time Event Delivery
 *
 * Streams substrate events to connected browsers via Server-Sent Events.
 * Uses a shared Redis subscriber with in-memory fan-out to Response objects.
 *
 * Architecture:
 *   Redis channel `substrate:{orgId}` → shared subscriber → fan-out to SSE responses
 *   One Redis subscription per org, unlimited browser connections per subscription.
 */

import type { Request, Response } from 'express';
import { getSubstrateSubscriber } from '../../services/substrate/redis';
import { logger } from '../../lib/logger';

// In-memory fan-out: orgId → Set of active SSE Response objects
const orgClients = new Map<string, Set<Response>>();

// Track whether we've subscribed to an org's Redis channel
const subscribedOrgs = new Set<string>();

// Lazy-init the subscriber and wire up the message handler once
let subscriberReady = false;

function ensureSubscriberHandler(): void {
  if (subscriberReady) return;
  subscriberReady = true;

  const subscriber = getSubstrateSubscriber();

  subscriber.on('message', (channel: string, message: string) => {
    // channel format: substrate:{orgId}
    const orgId = channel.replace('substrate:', '');
    const clients = orgClients.get(orgId);
    if (!clients || clients.size === 0) return;

    // Fan-out to all connected SSE responses for this org
    for (const res of clients) {
      try {
        // Extract event id from the message for Last-Event-ID reconnection
        let eventId = '';
        try {
          const parsed = JSON.parse(message);
          eventId = parsed.id || '';
        } catch {
          // If JSON parse fails, skip the id field
        }

        if (eventId) {
          res.write(`id: ${eventId}\n`);
        }
        res.write(`data: ${message}\n\n`);
      } catch {
        // Client disconnected — will be cleaned up on 'close' event
      }
    }
  });
}

/**
 * GET /api/events/stream
 * SSE endpoint — requires auth, scoped to user's organization
 */
export async function streamEvents(req: Request, res: Response): Promise<void> {
  const user = req.user;
  if (!user) {
    res.status(401).json({ success: false, error: 'Unauthorized' });
    return;
  }

  const orgId = user.organizationId;

  // SSE headers
  res.writeHead(200, {
    'Content-Type': 'text/event-stream',
    'Cache-Control': 'no-cache',
    'Connection': 'keep-alive',
    'X-Accel-Buffering': 'no', // Disable nginx buffering
  });

  // Send initial heartbeat so client knows connection is alive
  res.write(`data: {"type":"connected","organizationId":"${orgId}"}\n\n`);

  // Register this response in the fan-out map
  if (!orgClients.has(orgId)) {
    orgClients.set(orgId, new Set());
  }
  orgClients.get(orgId)!.add(res);

  // Ensure Redis subscriber is handling messages
  ensureSubscriberHandler();

  // Subscribe to this org's channel if not already subscribed
  if (!subscribedOrgs.has(orgId)) {
    const subscriber = getSubstrateSubscriber();
    await subscriber.subscribe(`substrate:${orgId}`);
    subscribedOrgs.add(orgId);
    logger.info('SSE: subscribed to org channel', { orgId });
  }

  // Heartbeat every 30s to keep connection alive through proxies
  const heartbeat = setInterval(() => {
    try {
      res.write(`: heartbeat\n\n`);
    } catch {
      clearInterval(heartbeat);
    }
  }, 30000);

  // Cleanup on client disconnect
  req.on('close', async () => {
    clearInterval(heartbeat);

    const clients = orgClients.get(orgId);
    if (clients) {
      clients.delete(res);

      // If no more clients for this org, unsubscribe from Redis
      if (clients.size === 0) {
        orgClients.delete(orgId);
        subscribedOrgs.delete(orgId);
        try {
          const subscriber = getSubstrateSubscriber();
          await subscriber.unsubscribe(`substrate:${orgId}`);
          logger.info('SSE: unsubscribed from org channel', { orgId });
        } catch {
          // Subscriber may already be closed
        }
      }
    }
  });
}
