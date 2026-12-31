/**
 * Substrate Handlers — Cross-Module Automation
 *
 * Registration point for substrate event-mesh handlers. The construction-ops
 * automation handlers (bid → project creation, contract-risk surfacing onto a
 * project) were removed along with the construction-management domain in this
 * engine-only extract. The substrate event mesh itself — the SSE stream and the
 * PG LISTEN/NOTIFY bridge for contract events — remains active. Register new
 * cross-module handlers here.
 */

import type { SubstrateService } from './SubstrateService';

export function registerHandlers(_service: SubstrateService): void {
  // No cross-module handlers in the engine-only build.
}
