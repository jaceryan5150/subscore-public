/**
 * Conversation API
 * RESTful endpoint for AI chat interactions with contract analysis
 */

import { Router, Request, Response } from "express";
import { z } from "zod";
import prisma from "../db/client";
import { requireAuth } from "../middleware/auth";
import { createAIAgent } from "../services/ai/AIAgent";
import { getEventService } from "../services/ai/learning/EventService";

const router = Router();

// Every conversation route requires authentication; each handler then scopes its
// data access to req.user.organizationId. Both the analysis/clause content the
// agent reads and the in-memory session it keeps are tenant data.
router.use(requireAuth);

// Store agent instances per session (in production, use Redis or similar)
const agentSessions = new Map<string, ReturnType<typeof createAIAgent>>();

// Request validation schema
const chatRequestSchema = z.object({
    message: z.string().min(1).max(5000),
    analysisId: z.string().uuid(),
    sessionId: z.string().optional(),
});

/**
 * Send a chat message
 * POST /api/conversation/chat
 */
router.post("/chat", async (req: Request, res: Response) => {
    try {
        const validation = chatRequestSchema.safeParse(req.body);
        if (!validation.success) {
            return res.status(400).json({
                error: "Invalid request",
                code: "VALIDATION_ERROR",
                details: validation.error.flatten(),
            });
        }

        if (!req.user) {
            return res.status(401).json({ error: "Authentication required", code: "UNAUTHENTICATED" });
        }
        const { organizationId, userId } = req.user;
        const { message, analysisId, sessionId } = validation.data;

        // Scope the lookup to the caller's org via the contract relation. A
        // cross-org (or missing) analysis is indistinguishable from not-found
        // (404). Org identity comes from the caller's token — NEVER derived from
        // the fetched row (that was an unauthenticated cross-tenant read+write).
        const analysis = await prisma.analysis.findFirst({
            where: { id: analysisId, contract: { organizationId } },
            select: { id: true },
        });

        if (!analysis) {
            return res.status(404).json({
                error: "Analysis not found",
                code: "ANALYSIS_NOT_FOUND",
            });
        }

        // Get or create agent for session. The session key is namespaced by org
        // AND user, so neither another tenant nor another user in the same org can
        // reach this agent (and its in-memory chat history), even if they pass an
        // identical sessionId.
        const logicalSessionId = sessionId || `${userId}-${analysisId}`;
        const sessionKey = `${organizationId}:${userId}:${logicalSessionId}`;
        let agent = agentSessions.get(sessionKey);

        if (!agent) {
            agent = createAIAgent(prisma);
            agentSessions.set(sessionKey, agent);
        }

        // Execute chat
        const response = await agent.chat(message, {
            analysisId,
            organizationId,
            userId,
        });

        // Log conversation event
        const eventService = getEventService(prisma);
        eventService.recordFeedback(
            {
                organizationId,
                analysisId,
                userId,
            },
            {
                feedbackType: "conversation",
                comment: message.substring(0, 200),
            }
        );

        return res.json({
            message: response.message,
            toolsUsed: response.toolsUsed,
            latencyMs: response.totalLatencyMs,
            sessionId: logicalSessionId,
        });
    } catch (error) {
        console.error("[Conversation API] Error:", error);
        return res.status(500).json({
            error: "Failed to process message",
            code: "INTERNAL_ERROR",
        });
    }
});

/**
 * Get conversation history
 * GET /api/conversation/history/:sessionId
 */
router.get("/history/:sessionId", async (req: Request, res: Response) => {
    try {
        if (!req.user) {
            return res.status(401).json({ error: "Authentication required", code: "UNAUTHENTICATED" });
        }
        const { sessionId } = req.params;
        const agent = agentSessions.get(`${req.user.organizationId}:${req.user.userId}:${sessionId}`);

        if (!agent) {
            return res.json({ history: [] });
        }

        const history = agent.getHistory();
        return res.json({
            history: history.map((msg: { role: string; content: string }) => ({
                role: msg.role,
                content: msg.content,
            })),
        });
    } catch (error) {
        console.error("[Conversation API] Error:", error);
        return res.status(500).json({
            error: "Failed to get history",
            code: "INTERNAL_ERROR",
        });
    }
});

/**
 * Clear conversation history
 * DELETE /api/conversation/:sessionId
 */
router.delete("/:sessionId", async (req: Request, res: Response) => {
    try {
        if (!req.user) {
            return res.status(401).json({ error: "Authentication required", code: "UNAUTHENTICATED" });
        }
        const { sessionId } = req.params;
        const agent = agentSessions.get(`${req.user.organizationId}:${req.user.userId}:${sessionId}`);

        if (agent) {
            agent.clearHistory();
        }

        return res.json({ success: true });
    } catch (error) {
        console.error("[Conversation API] Error:", error);
        return res.status(500).json({
            error: "Failed to clear history",
            code: "INTERNAL_ERROR",
        });
    }
});

/**
 * Suggested questions for an analysis
 * GET /api/conversation/suggestions/:analysisId
 */
router.get("/suggestions/:analysisId", async (req: Request, res: Response) => {
    try {
        if (!req.user) {
            return res.status(401).json({ error: "Authentication required", code: "UNAUTHENTICATED" });
        }
        const { analysisId } = req.params;

        // Scope to the caller's org via the contract relation; a cross-org or
        // missing analysis returns 404 (no existence oracle).
        const analysis = await prisma.analysis.findFirst({
            where: { id: analysisId, contract: { organizationId: req.user.organizationId } },
            select: {
                overallRiskLevel: true,
                clauses: {
                    where: { adjustedRiskScore: { gte: 70 } },
                    orderBy: { adjustedRiskScore: "desc" },
                    select: { clauseType: true },
                    take: 3,
                },
            },
        });

        if (!analysis) {
            return res.status(404).json({
                error: "Analysis not found",
                code: "ANALYSIS_NOT_FOUND",
            });
        }

        // Generate contextual suggestions
        const suggestions: string[] = [
            "What are the riskiest clauses in this contract?",
            "Summarize the key concerns I should address",
        ];

        if (analysis.overallRiskLevel === "high") {
            suggestions.push("What's my total financial exposure?");
            suggestions.push("What should I prioritize in negotiations?");
        }

        if (analysis.clauses.length > 0) {
            const types = [...new Set(analysis.clauses.map((c: { clauseType: string | null }) => c.clauseType))];
            if (types.includes("indemnification")) {
                suggestions.push("Explain the indemnification risks");
            }
            if (types.includes("limitation_of_liability")) {
                suggestions.push("Are the liability limits reasonable?");
            }
        }

        return res.json({ suggestions: suggestions.slice(0, 5) });
    } catch (error) {
        console.error("[Conversation API] Error:", error);
        return res.status(500).json({
            error: "Failed to get suggestions",
            code: "INTERNAL_ERROR",
        });
    }
});

export default router;
