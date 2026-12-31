/**
 * Tool Registry
 * Central registry of all available tools that AI agents can invoke
 */

import type { ToolDefinition, ToolCategory } from "./types";

// ========================================
// Tool Definitions
// ========================================

const findClausesTool: ToolDefinition = {
    name: "find_clauses",
    description: "Search and filter clauses in the current analysis by risk level, type, or other criteria",
    category: "query",
    parameters: [
        { name: "riskLevel", type: "string", description: "Filter by risk level: low, medium, or high", required: false, enum: ["low", "medium", "high"] },
        { name: "clauseType", type: "string", description: "Filter by clause type (e.g., indemnity, payment, termination)", required: false },
        { name: "minRiskScore", type: "number", description: "Minimum risk score (0-100)", required: false },
        { name: "maxRiskScore", type: "number", description: "Maximum risk score (0-100)", required: false },
        { name: "hasNegotiationPoints", type: "boolean", description: "Only return clauses with negotiation recommendations", required: false },
        { name: "limit", type: "number", description: "Maximum number of results to return (default: 20)", required: false },
    ],
    openAISchema: {
        type: "function",
        function: {
            name: "find_clauses",
            description: "Search and filter clauses in the current analysis by risk level, type, or other criteria",
            parameters: {
                type: "object",
                properties: {
                    riskLevel: { type: "string", enum: ["low", "medium", "high"], description: "Filter by risk level" },
                    clauseType: { type: "string", description: "Filter by clause type" },
                    minRiskScore: { type: "number", description: "Minimum risk score (0-100)" },
                    maxRiskScore: { type: "number", description: "Maximum risk score (0-100)" },
                    hasNegotiationPoints: { type: "boolean", description: "Only return clauses with negotiation recommendations" },
                    limit: { type: "number", description: "Maximum results (default: 20)" },
                },
                required: [],
            },
        },
    },
};

const calculateExposureTool: ToolDefinition = {
    name: "calculate_exposure",
    description: "Calculate the total financial risk exposure from contract clauses",
    category: "calculate",
    parameters: [
        { name: "clauseIds", type: "array", description: "Specific clause IDs to include (optional)", required: false },
        { name: "includeAll", type: "boolean", description: "Include all clauses in calculation", required: false },
    ],
    openAISchema: {
        type: "function",
        function: {
            name: "calculate_exposure",
            description: "Calculate the total financial risk exposure from contract clauses",
            parameters: {
                type: "object",
                properties: {
                    clauseIds: { type: "array", items: { type: "string" }, description: "Specific clause IDs to include" },
                    includeAll: { type: "boolean", description: "Include all clauses in calculation" },
                },
                required: [],
            },
        },
    },
};

const getAnalysisSummaryTool: ToolDefinition = {
    name: "get_analysis_summary",
    description: "Get a summary of the current contract analysis including risk breakdown and key findings",
    category: "query",
    parameters: [
        { name: "includeClauseBreakdown", type: "boolean", description: "Include breakdown by clause type", required: false },
        { name: "includeRecommendations", type: "boolean", description: "Include top recommendations", required: false },
    ],
    openAISchema: {
        type: "function",
        function: {
            name: "get_analysis_summary",
            description: "Get a summary of the current contract analysis",
            parameters: {
                type: "object",
                properties: {
                    includeClauseBreakdown: { type: "boolean", description: "Include breakdown by clause type" },
                    includeRecommendations: { type: "boolean", description: "Include top recommendations" },
                },
                required: [],
            },
        },
    },
};

const getClauseDetailsTool: ToolDefinition = {
    name: "get_clause_details",
    description: "Get detailed information about a specific clause including full text, risk assessment, and recommendations",
    category: "query",
    parameters: [
        { name: "clauseId", type: "string", description: "The ID of the clause to retrieve", required: true },
    ],
    openAISchema: {
        type: "function",
        function: {
            name: "get_clause_details",
            description: "Get detailed information about a specific clause",
            parameters: {
                type: "object",
                properties: {
                    clauseId: { type: "string", description: "The ID of the clause to retrieve" },
                },
                required: ["clauseId"],
            },
        },
    },
};

const countClausesByRiskTool: ToolDefinition = {
    name: "count_clauses_by_risk",
    description: "Count clauses grouped by risk level",
    category: "query",
    parameters: [],
    openAISchema: {
        type: "function",
        function: {
            name: "count_clauses_by_risk",
            description: "Count clauses grouped by risk level",
            parameters: {
                type: "object",
                properties: {},
                required: [],
            },
        },
    },
};

const getNegotiationPrioritiesTool: ToolDefinition = {
    name: "get_negotiation_priorities",
    description: "Get the prioritized list of clauses that need negotiation, ordered by importance",
    category: "query",
    parameters: [
        { name: "limit", type: "number", description: "Maximum number of priorities to return", required: false },
    ],
    openAISchema: {
        type: "function",
        function: {
            name: "get_negotiation_priorities",
            description: "Get prioritized list of clauses needing negotiation",
            parameters: {
                type: "object",
                properties: {
                    limit: { type: "number", description: "Maximum number of results" },
                },
                required: [],
            },
        },
    },
};

// ========================================
// Tool Registry Class
// ========================================

export class ToolRegistry {
    private tools: Map<string, ToolDefinition> = new Map();

    constructor() {
        // Register all built-in tools
        this.register(findClausesTool);
        this.register(calculateExposureTool);
        this.register(getAnalysisSummaryTool);
        this.register(getClauseDetailsTool);
        this.register(countClausesByRiskTool);
        this.register(getNegotiationPrioritiesTool);

        console.log(`[ToolRegistry] Initialized with ${this.tools.size} tools`);
    }

    /**
     * Register a new tool
     */
    register(tool: ToolDefinition): void {
        if (this.tools.has(tool.name)) {
            console.warn(`[ToolRegistry] Overwriting existing tool: ${tool.name}`);
        }
        this.tools.set(tool.name, tool);
    }

    /**
     * Get a tool by name
     */
    get(name: string): ToolDefinition | undefined {
        return this.tools.get(name);
    }

    /**
     * Get all tools
     */
    getAll(): ToolDefinition[] {
        return Array.from(this.tools.values());
    }

    /**
     * Get tools by category
     */
    getByCategory(category: ToolCategory): ToolDefinition[] {
        return this.getAll().filter((t) => t.category === category);
    }

    /**
     * Get OpenAI function calling format for all tools
     */
    getOpenAITools(): Array<ToolDefinition["openAISchema"]> {
        return this.getAll().map((t) => t.openAISchema);
    }

    /**
     * Get tool names
     */
    getToolNames(): string[] {
        return Array.from(this.tools.keys());
    }

    /**
     * Check if a tool exists
     */
    has(name: string): boolean {
        return this.tools.has(name);
    }
}

// Export singleton instance
export const toolRegistry = new ToolRegistry();
