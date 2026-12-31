/**
 * AI Agent with Tool Calling
 * Agent that can use tools to answer questions and perform actions
 */

import type { PrismaClient } from "@prisma/client";
import type { ToolExecutionContext, ToolCall, ToolCallResult } from "./tools/types";
import { aiGateway } from "./AIGateway";
import { toolRegistry } from "./tools/ToolRegistry";
import { createToolExecutor, ToolExecutor } from "./tools/ToolExecutor";

// ========================================
// Types
// ========================================

export interface AgentMessage {
    role: "user" | "assistant" | "system" | "tool";
    content: string;
    toolCalls?: ToolCall[];
    toolCallId?: string;
}

export interface AgentResponse {
    message: string;
    toolsUsed: string[];
    totalLatencyMs: number;
}

// ========================================
// AI Agent Class
// ========================================

export class AIAgent {
    private toolExecutor: ToolExecutor;
    private conversationHistory: AgentMessage[] = [];
    private systemPrompt: string;

    constructor(prisma: PrismaClient) {
        this.toolExecutor = createToolExecutor(prisma);
        this.systemPrompt = this.buildSystemPrompt();
    }

    /**
     * Build the system prompt for the agent
     */
    private buildSystemPrompt(): string {
        const toolDescriptions = toolRegistry
            .getAll()
            .map((t) => `- ${t.name}: ${t.description}`)
            .join("\n");

        return `You are an AI assistant helping users understand and navigate their construction contract analysis.

**Your Capabilities:**
You have access to the following tools to help answer questions:
${toolDescriptions}

**Guidelines:**
1. Use tools to get accurate, up-to-date information about the contract analysis
2. Be specific when reporting findings (mention clause numbers, exact risk scores, etc.)
3. Prioritize the most important information first
4. If the user asks about specific clauses, use get_clause_details to get full information
5. If asked about risk or exposure, use calculate_exposure for financial analysis
6. Always provide actionable insights when possible

**Response Style:**
- Be concise but thorough
- Use bullet points for lists
- Highlight critical issues clearly
- Suggest next steps when appropriate`;
    }

    /**
     * Process a user query with tool calling
     */
    async chat(
        query: string,
        context: ToolExecutionContext
    ): Promise<AgentResponse> {
        const startTime = Date.now();
        const toolsUsed: string[] = [];

        // Add user message to history
        this.conversationHistory.push({
            role: "user",
            content: query,
        });

        // Build messages for AI
        const messages = [
            { role: "system" as const, content: this.systemPrompt },
            ...this.conversationHistory.map((m) => ({
                role: m.role as "user" | "assistant" | "system",
                content: m.content,
            })),
        ];

        try {
            // First AI call - may include tool calls
            const response = await aiGateway.execute<{
                content?: string;
                tool_calls?: Array<{
                    id: string;
                    function: {
                        name: string;
                        arguments: string;
                    };
                }>;
            }>({
                task: {
                    type: "conversation",
                    complexity: "medium",
                    organizationId: context.organizationId,
                    analysisId: context.analysisId,
                },
                systemPrompt: this.systemPrompt,
                userPrompt: JSON.stringify(messages),
                responseFormat: "json",
            });

            // Check if AI wants to call tools
            if (response.data.tool_calls && response.data.tool_calls.length > 0) {
                // Parse and execute tool calls
                const toolCalls: ToolCall[] = response.data.tool_calls.map((tc) => ({
                    id: tc.id,
                    name: tc.function.name,
                    arguments: JSON.parse(tc.function.arguments),
                }));

                console.log(`[AIAgent] Executing ${toolCalls.length} tool calls...`);

                const toolResults = await this.toolExecutor.executeMany(toolCalls, context);

                // Track which tools were used
                for (const call of toolCalls) {
                    toolsUsed.push(call.name);
                }

                // Add tool results to context and get final response
                const toolResultsMessage = toolResults
                    .map((r) => {
                        if (r.result.success) {
                            return `Tool ${r.result.toolName} result: ${JSON.stringify(r.result.data)}`;
                        } else {
                            return `Tool ${r.result.toolName} error: ${r.result.error}`;
                        }
                    })
                    .join("\n\n");

                // Second AI call with tool results
                const finalResponse = await aiGateway.execute<{ content: string }>({
                    task: {
                        type: "conversation",
                        complexity: "low",
                        organizationId: context.organizationId,
                        analysisId: context.analysisId,
                    },
                    systemPrompt: this.systemPrompt,
                    userPrompt: `${query}\n\n---\nTool Results:\n${toolResultsMessage}\n\nBased on these tool results, provide a helpful response to the user.`,
                    responseFormat: "text",
                });

                const assistantMessage = typeof finalResponse.data === "string"
                    ? finalResponse.data
                    : finalResponse.data.content;

                // Add to history
                this.conversationHistory.push({
                    role: "assistant",
                    content: assistantMessage,
                });

                return {
                    message: assistantMessage,
                    toolsUsed,
                    totalLatencyMs: Date.now() - startTime,
                };
            }

            // No tool calls - return direct response
            const assistantMessage = typeof response.data === "string"
                ? response.data
                : response.data.content || "I couldn't process that request.";

            this.conversationHistory.push({
                role: "assistant",
                content: assistantMessage,
            });

            return {
                message: assistantMessage,
                toolsUsed: [],
                totalLatencyMs: Date.now() - startTime,
            };
        } catch (error) {
            console.error("[AIAgent] Error processing query:", error);

            const errorMessage = "I encountered an error processing your request. Please try again.";

            this.conversationHistory.push({
                role: "assistant",
                content: errorMessage,
            });

            return {
                message: errorMessage,
                toolsUsed: [],
                totalLatencyMs: Date.now() - startTime,
            };
        }
    }

    /**
     * Clear conversation history
     */
    clearHistory(): void {
        this.conversationHistory = [];
    }

    /**
     * Get conversation history
     */
    getHistory(): AgentMessage[] {
        return [...this.conversationHistory];
    }
}

// Factory function
export function createAIAgent(prisma: PrismaClient): AIAgent {
    return new AIAgent(prisma);
}
