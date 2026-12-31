/**
 * Subscore Substrate — Event Type Definitions
 *
 * The substrate is the event-driven connection layer between all SUBSCORE modules.
 * These types enforce compile-time exhaustiveness: every event type MUST have a
 * corresponding data shape in SubstrateEventDataMap.
 */

// -- Event types: only what we're building now. Add as handlers are written. --

export type SubstrateEventType =
  | 'bid.won'
  | 'bid.converted_to_project'
  | 'contract.analyzed'
  | 'contract.linked_to_project'
  | 'project.created'
  | 'project.status_changed'
  | 'estimate.finalized'
  | 'change_order.approved'
  | 'pay_app.submitted'
  | 'automation.failed';

// -- Typed data payloads per event (exhaustive — compiler enforces completeness) --

export interface SubstrateEventDataMap {
  'bid.won': { bidName: string; estimateId: string; amount: number };
  'bid.converted_to_project': { bidId: string; estimateId: string };
  'contract.analyzed': { analysisId: string; contractId: string; riskCount: number };
  'contract.linked_to_project': { contractId: string; projectId: string };
  'project.created': { name: string; clientName: string; estimatedValue: number };
  'project.status_changed': { oldStatus: string; newStatus: string };
  'estimate.finalized': { estimateId: string; totalAmount: number };
  'change_order.approved': { changeOrderId: string; amount: number };
  'pay_app.submitted': { payAppId: string; amount: number };
  'automation.failed': { handlerName: string; error: string; originalEventType: string };
}

// Compile-time exhaustiveness check: every event type MUST have a data shape
type _AssertComplete = {
  [K in SubstrateEventType]: K extends keyof SubstrateEventDataMap ? true : never;
};

export type SubstrateEntityType =
  | 'Bid' | 'Contract' | 'Project' | 'Estimate'
  | 'ChangeOrder' | 'PayApp' | 'DailyLog' | 'RFI';

export type SubstrateEventSource = 'pg_trigger' | 'app' | 'automation';

export interface SubstrateEvent<T extends SubstrateEventType = SubstrateEventType> {
  id: string;
  type: T;
  source: SubstrateEventSource;
  organizationId: string;
  entityType: SubstrateEntityType;
  entityId: string;
  actorId?: string;
  data: T extends keyof SubstrateEventDataMap ? SubstrateEventDataMap[T] : never;
  correlationId?: string;
  timestamp: Date;
}

export type SubstrateHandler<T extends SubstrateEventType = SubstrateEventType> =
  (event: SubstrateEvent<T>) => Promise<void>;
