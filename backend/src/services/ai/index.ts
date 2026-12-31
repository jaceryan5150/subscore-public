/**
 * AI Services - Public Exports
 * 
 * The AI Gateway is the single entry point for all AI operations.
 * It provides:
 * - Intelligent model selection based on task type
 * - Automatic fallback chains when models fail
 * - Response caching to reduce costs
 * - Token usage and cost tracking per organization
 * - Request timeouts
 * - Tool execution for dynamic function calling
 * - Event sourcing for audit trail and learning
 */

// Main gateway
export { aiGateway, AIGateway, classify, analyze, generate, summarize } from "./AIGateway";

// Model routing
export { modelRouter, ModelRouter, type ModelSelection } from "./ModelRouter";

// Cost tracking
export { costTracker, CostTracker } from "./CostTracker";

// Caching
export { aiCache, AICache } from "./AICache";

// AI Agent with tool calling
export { AIAgent, createAIAgent, type AgentMessage, type AgentResponse } from "./AIAgent";

// Tool execution framework
export {
    toolRegistry,
    ToolRegistry,
    ToolExecutor,
    createToolExecutor,
    type ToolDefinition,
    type ToolExecutionContext,
    type ToolExecutionResult,
    type ToolCall,
    type ToolCallResult,
} from "./tools";

// Learning and feedback system
export {
    EventService,
    getEventService,
    TrainingExampleService,
    createTrainingExampleService,
    MetricsService,
    createMetricsService,
    type EventContext,
    type AIEventType,
    type TrainingExampleInput,
    type MetricsInput,
    type MetricsSummary,
} from "./learning";

// Types
export type {
    AIModel,
    AIProvider,
    AIRequest,
    AIResponse,
    AITaskContext,
    AITaskType,
    CacheEntry,
    CostRecord,
    CostSummary,
    IAIGateway,
    ModelConfig,
    TokenUsage,
} from "./types";

export { MODEL_CONFIGS } from "./types";
