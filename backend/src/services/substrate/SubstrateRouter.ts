/**
 * SubstrateRouter — Event Dispatcher
 *
 * Dispatches SubstrateEvents to registered handlers.
 * Handlers execute in registration order (no priority system — YAGNI).
 * Each handler is isolated: one handler's failure doesn't block others.
 */

import { logger } from '../../lib/logger';
import type { SubstrateEvent, SubstrateEventType, SubstrateHandler } from './types';

interface RegisteredHandler {
  name: string;
  handler: SubstrateHandler;
}

export class SubstrateRouter {
  private handlers = new Map<SubstrateEventType, RegisteredHandler[]>();

  /**
   * Register a handler for an event type.
   * Handlers execute in the order they are registered.
   */
  on<T extends SubstrateEventType>(
    type: T,
    name: string,
    handler: SubstrateHandler<T>,
  ): void {
    const list = this.handlers.get(type) ?? [];
    list.push({ name, handler: handler as SubstrateHandler });
    this.handlers.set(type, list);
    logger.debug(`Substrate handler registered: "${name}" for ${type}`);
  }

  /**
   * Dispatch an event to all registered handlers.
   * Errors are caught per-handler to prevent cascade failures.
   */
  async dispatch(event: SubstrateEvent): Promise<void> {
    const matched = this.handlers.get(event.type);
    if (!matched?.length) return;

    for (const { name, handler } of matched) {
      try {
        await handler(event);
      } catch (err) {
        logger.error(`Substrate handler "${name}" failed`, {
          eventType: event.type,
          eventId: event.id,
          entityId: event.entityId,
          error: err instanceof Error ? err.message : String(err),
        });
        // Error isolation: don't re-throw, don't dispatch automation.failed
        // to avoid recursive event loops
      }
    }
  }

  /**
   * Get count of registered handlers (useful for bootstrap logging)
   */
  get handlerCount(): number {
    let count = 0;
    for (const handlers of this.handlers.values()) {
      count += handlers.length;
    }
    return count;
  }
}
