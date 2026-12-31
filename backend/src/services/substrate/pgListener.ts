/**
 * PG Listener — PostgreSQL LISTEN/NOTIFY Bridge
 *
 * Listens for pg_notify('substrate_events', payload) from PG triggers
 * and bridges them into the SubstrateService event mesh.
 *
 * Uses a dedicated pg.Client (not from pool) because:
 *   - LISTEN requires a persistent connection
 *   - PgBouncer in transaction mode silently drops LISTEN/NOTIFY
 *   - The client must stay connected, not return to a pool
 */

import { Client } from 'pg';
import { z } from 'zod';
import { logger } from '../../lib/logger';
import type { SubstrateService } from './SubstrateService';
import type { SubstrateEventType, SubstrateEntityType } from './types';

// Zod validation at the PG boundary — never trust raw pg_notify payloads
const pgNotifyPayload = z.object({
  event_type: z.string(),
  entity_id: z.string(),
  organization_id: z.string(),
  operation: z.enum(['INSERT', 'UPDATE', 'DELETE']),
  changes: z.object({
    old_status: z.string().optional(),
    new_status: z.string().optional(),
  }).optional(),
  truncated: z.boolean().optional(),
});

type PgNotifyPayload = z.infer<typeof pgNotifyPayload>;

/**
 * Map PG table events to typed SubstrateEventTypes.
 * Only events we care about are mapped — everything else returns null.
 */
function mapPgEventType(payload: PgNotifyPayload): SubstrateEventType | null {
  const { event_type, changes } = payload;

  if (event_type === 'bids.updated' && changes?.new_status === 'won') return 'bid.won';
  if (event_type === 'contracts.updated' && changes?.new_status === 'completed') return 'contract.analyzed';
  if (event_type === 'projects.created') return 'project.created';
  if (event_type === 'projects.updated' && changes?.new_status) return 'project.status_changed';
  if (event_type === 'change_orders.updated' && changes?.new_status === 'approved') return 'change_order.approved';
  if (event_type === 'pay_apps.updated' && changes?.new_status === 'submitted') return 'pay_app.submitted';

  // Unmapped events are expected — not all DB changes need substrate handling
  return null;
}

/**
 * Map PG table name to SubstrateEntityType
 */
function mapEntityType(tableName: string): SubstrateEntityType {
  const mapping: Record<string, SubstrateEntityType> = {
    bids: 'Bid',
    contracts: 'Contract',
    projects: 'Project',
    estimates: 'Estimate',
    change_orders: 'ChangeOrder',
    pay_apps: 'PayApp',
    daily_logs: 'DailyLog',
    rfis: 'RFI',
  };
  return mapping[tableName] ?? 'Project'; // Fallback
}

/**
 * Build minimal event data from PG trigger payload.
 * Handlers fetch full data via Prisma — PG payloads are IDs only.
 */
function buildEventData(type: SubstrateEventType, payload: PgNotifyPayload): any {
  switch (type) {
    case 'project.status_changed':
      return {
        oldStatus: payload.changes?.old_status ?? '',
        newStatus: payload.changes?.new_status ?? '',
      };
    case 'bid.won':
      return { bidName: '', estimateId: '', amount: 0 }; // Handler fetches full data
    case 'contract.analyzed':
      return { analysisId: '', contractId: payload.entity_id, riskCount: 0 };
    case 'change_order.approved':
      return { changeOrderId: payload.entity_id, amount: 0 };
    case 'pay_app.submitted':
      return { payAppId: payload.entity_id, amount: 0 };
    case 'project.created':
      return { name: '', clientName: '', estimatedValue: 0 };
    default:
      return {};
  }
}

/**
 * Manages a persistent PG LISTEN connection with auto-reconnect.
 * Neon suspends compute after idle (~5 min free, configurable on paid),
 * which drops direct connections. This wrapper reconnects with backoff.
 */
class PgListenerConnection {
  private client: Client | null = null;
  private reconnectAttempt = 0;
  private maxReconnectDelay = 30_000; // 30s cap
  private shutdownRequested = false;
  private reconnectTimer: ReturnType<typeof setTimeout> | null = null;

  constructor(
    private databaseUrl: string,
    private substrateService: SubstrateService,
  ) {}

  async start(): Promise<void> {
    await this.connect();
  }

  async end(): Promise<void> {
    this.shutdownRequested = true;
    if (this.reconnectTimer) clearTimeout(this.reconnectTimer);
    if (this.client) {
      await this.client.end().catch(() => {});
      this.client = null;
    }
  }

  private async connect(): Promise<void> {
    const client = new Client({
      connectionString: this.databaseUrl,
      keepAlive: true,
      // Neon direct connections need SSL in production
      ssl: this.databaseUrl.includes('neon.tech') ? { rejectUnauthorized: false } : undefined,
    });

    client.on('notification', (msg) => this.handleNotification(msg));

    client.on('error', (err) => {
      logger.error('PG listener connection error', { error: err.message });
      this.client = null;
      this.scheduleReconnect();
    });

    client.on('end', () => {
      if (!this.shutdownRequested) {
        logger.warn('PG listener connection closed unexpectedly');
        this.client = null;
        this.scheduleReconnect();
      }
    });

    await client.connect();
    await client.query('LISTEN substrate_events');
    this.client = client;
    this.reconnectAttempt = 0; // Reset on successful connection

    logger.info('PG substrate listener connected on channel "substrate_events"');
  }

  private scheduleReconnect(): void {
    if (this.shutdownRequested) return;

    // Exponential backoff: 1s, 2s, 4s, 8s, 16s, 30s, 30s, ...
    const delay = Math.min(1000 * 2 ** this.reconnectAttempt, this.maxReconnectDelay);
    this.reconnectAttempt++;

    logger.info(`PG listener reconnecting in ${delay}ms (attempt ${this.reconnectAttempt})`);

    this.reconnectTimer = setTimeout(async () => {
      try {
        await this.connect();
      } catch (err) {
        logger.error('PG listener reconnect failed', {
          attempt: this.reconnectAttempt,
          error: err instanceof Error ? err.message : String(err),
        });
        this.scheduleReconnect();
      }
    }, delay);
  }

  private handleNotification(msg: { payload?: string }): void {
    if (!msg.payload) {
      logger.warn('PG notification with no payload');
      return;
    }

    let rawPayload: unknown;
    try {
      rawPayload = JSON.parse(msg.payload);
    } catch {
      logger.error('PG notification: invalid JSON', { payload: msg.payload.substring(0, 200) });
      return;
    }

    const parsed = pgNotifyPayload.safeParse(rawPayload);
    if (!parsed.success) {
      logger.error('PG notification: validation failed', {
        error: parsed.error.message,
      });
      return;
    }

    const payload = parsed.data;
    const eventType = mapPgEventType(payload);
    if (!eventType) return; // Unmapped event — skip silently

    const tableName = payload.event_type.split('.')[0];

    this.substrateService.emit({
      type: eventType,
      source: 'pg_trigger',
      organizationId: payload.organization_id,
      entityType: mapEntityType(tableName),
      entityId: payload.entity_id,
      data: buildEventData(eventType, payload),
    }).catch(err => {
      logger.error('PG listener: emit failed', {
        eventType,
        entityId: payload.entity_id,
        error: err instanceof Error ? err.message : String(err),
      });
    });
  }
}

export async function startPgListener(
  databaseUrl: string,
  substrateService: SubstrateService,
): Promise<{ end: () => Promise<void> }> {
  const listener = new PgListenerConnection(databaseUrl, substrateService);
  await listener.start();
  return listener;
}
