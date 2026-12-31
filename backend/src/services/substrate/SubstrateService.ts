/**
 * SubstrateService — Emit, Persist, Broadcast
 *
 * Central service for the Subscore substrate event mesh.
 * Every event follows the same path:
 *   1. Persist to substrate_events table (the organizational memory)
 *   2. Dispatch to local handlers via SubstrateRouter
 *   3. Publish to Redis for SSE delivery to connected browsers
 */

import { randomUUID } from 'node:crypto';
import type { PrismaClient } from '@prisma/client';
import type Redis from 'ioredis';
import type { Logger } from 'winston';
import { SubstrateRouter } from './SubstrateRouter';
import type {
  SubstrateEvent,
  SubstrateEventType,
  SubstrateEventDataMap,
  SubstrateEventSource,
  SubstrateEntityType,
} from './types';

interface SubstrateServiceDeps {
  router: SubstrateRouter;
  publisher: Redis;
  prisma: PrismaClient;
  logger: Logger;
}

interface EmitInput<T extends SubstrateEventType> {
  type: T;
  source: SubstrateEventSource;
  organizationId: string;
  entityType: SubstrateEntityType;
  entityId: string;
  actorId?: string;
  data: SubstrateEventDataMap[T];
  correlationId?: string;
}

export class SubstrateService {
  private deps: SubstrateServiceDeps;

  constructor(deps: SubstrateServiceDeps) {
    this.deps = deps;
  }

  /**
   * Emit a substrate event.
   * Persists → dispatches to handlers → publishes to Redis for SSE.
   */
  async emit<T extends SubstrateEventType>(input: EmitInput<T>): Promise<string> {
    const event = {
      ...input,
      id: randomUUID(),
      timestamp: new Date(),
    } as SubstrateEvent<T>;

    // 1. Persist (direct write — buffer post-demo if needed)
    await this.deps.prisma.substrateEvent.create({
      data: {
        id: event.id,
        type: event.type,
        source: event.source,
        organizationId: event.organizationId,
        entityType: event.entityType,
        entityId: event.entityId,
        actorId: event.actorId ?? null,
        data: event.data as any, // Prisma Json accepts any serializable
        correlationId: event.correlationId ?? null,
      },
    });

    // 2. Dispatch to local handlers
    await this.deps.router.dispatch(event as SubstrateEvent).catch(err => {
      this.deps.logger.error('Substrate dispatch failed', {
        eventId: event.id,
        eventType: event.type,
        error: err instanceof Error ? err.message : String(err),
      });
    });

    // 3. Publish to Redis for SSE delivery (org-scoped channel)
    await this.deps.publisher.publish(
      `substrate:${event.organizationId}`,
      JSON.stringify(event),
    ).catch(err => {
      this.deps.logger.error('Substrate Redis publish failed', {
        eventId: event.id,
        error: err instanceof Error ? err.message : String(err),
      });
    });

    return event.id;
  }

  get router(): SubstrateRouter {
    return this.deps.router;
  }
}
