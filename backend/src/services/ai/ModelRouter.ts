/**
 * Model Router
 * Intelligent model selection based on task type and context
 */

import { z } from "zod";
import type {
    AIModel,
    AITaskContext,
    ModelConfig,
    MODEL_CONFIGS,
} from "./types";

// ========================================
// Model Selection Rules
// ========================================

interface ModelSelectionRule {
    taskType: AITaskContext["type"];
    complexity: AITaskContext["complexity"];
    preferredModel: AIModel;
    fallbackModels: AIModel[];
}

const SELECTION_RULES: ModelSelectionRule[] = [
    // Classification tasks - use cheaper, faster models
    {
        taskType: "classification",
        complexity: "low",
        preferredModel: "gpt-4o-mini",
        fallbackModels: ["gpt-4o"],
    },
    {
        taskType: "classification",
        complexity: "medium",
        preferredModel: "gpt-4o-mini",
        fallbackModels: ["gpt-4o"],
    },
    {
        taskType: "classification",
        complexity: "high",
        preferredModel: "gpt-4o",
        fallbackModels: ["gpt-4o-mini"],
    },

    // Extraction tasks - structured output important
    {
        taskType: "extraction",
        complexity: "low",
        preferredModel: "gpt-4o-mini",
        fallbackModels: ["gpt-4o"],
    },
    {
        taskType: "extraction",
        complexity: "medium",
        preferredModel: "gpt-4o-mini",
        fallbackModels: ["gpt-4o"],
    },
    {
        taskType: "extraction",
        complexity: "high",
        preferredModel: "gpt-4o",
        fallbackModels: ["gpt-4o-mini"],
    },

    // Analysis tasks - need reasoning capability
    {
        taskType: "analysis",
        complexity: "low",
        preferredModel: "gpt-4o-mini",
        fallbackModels: ["gpt-4o"],
    },
    {
        taskType: "analysis",
        complexity: "medium",
        preferredModel: "gpt-4o",
        fallbackModels: ["gpt-4o-mini"],
    },
    {
        taskType: "analysis",
        complexity: "high",
        preferredModel: "gpt-4o",
        fallbackModels: ["gpt-4-turbo"],
    },

    // Generation tasks - quality matters
    {
        taskType: "generation",
        complexity: "low",
        preferredModel: "gpt-4o-mini",
        fallbackModels: ["gpt-4o"],
    },
    {
        taskType: "generation",
        complexity: "medium",
        preferredModel: "gpt-4o",
        fallbackModels: ["gpt-4o-mini"],
    },
    {
        taskType: "generation",
        complexity: "high",
        preferredModel: "gpt-4o",
        fallbackModels: ["gpt-4-turbo"],
    },

    // Summarization - balanced
    {
        taskType: "summarization",
        complexity: "low",
        preferredModel: "gpt-4o-mini",
        fallbackModels: ["gpt-4o"],
    },
    {
        taskType: "summarization",
        complexity: "medium",
        preferredModel: "gpt-4o-mini",
        fallbackModels: ["gpt-4o"],
    },
    {
        taskType: "summarization",
        complexity: "high",
        preferredModel: "gpt-4o",
        fallbackModels: ["gpt-4o-mini"],
    },

    // Conversation - fast responses preferred
    {
        taskType: "conversation",
        complexity: "low",
        preferredModel: "gpt-4o-mini",
        fallbackModels: ["gpt-4o"],
    },
    {
        taskType: "conversation",
        complexity: "medium",
        preferredModel: "gpt-4o-mini",
        fallbackModels: ["gpt-4o"],
    },
    {
        taskType: "conversation",
        complexity: "high",
        preferredModel: "gpt-4o",
        fallbackModels: ["gpt-4o-mini"],
    },

    // Vision - requires vision-capable model
    {
        taskType: "vision",
        complexity: "low",
        preferredModel: "gpt-4o",
        fallbackModels: ["gpt-4-turbo"],
    },
    {
        taskType: "vision",
        complexity: "medium",
        preferredModel: "gpt-4o",
        fallbackModels: ["gpt-4-turbo"],
    },
    {
        taskType: "vision",
        complexity: "high",
        preferredModel: "gpt-4o",
        fallbackModels: ["gpt-4-turbo"],
    },
];

// ========================================
// Model Router Class
// ========================================

export interface ModelSelection {
    model: AIModel;
    config: ModelConfig;
    fallbacks: AIModel[];
    reason: string;
}

export class ModelRouter {
    private enabledProviders: Set<string>;

    constructor() {
        // Check which providers are enabled based on env vars
        this.enabledProviders = new Set<string>();

        if (process.env.OPENAI_API_KEY) {
            this.enabledProviders.add("openai");
        }
        if (process.env.ANTHROPIC_API_KEY) {
            this.enabledProviders.add("anthropic");
        }
        if (process.env.GOOGLE_AI_API_KEY) {
            this.enabledProviders.add("google");
        }

        if (this.enabledProviders.size === 0) {
            console.warn(
                "[ModelRouter] No AI providers configured. Set OPENAI_API_KEY, ANTHROPIC_API_KEY, or GOOGLE_AI_API_KEY."
            );
        }
    }

    /**
     * Select the best model for a given task context
     */
    selectModel(task: AITaskContext): ModelSelection {
        // Find matching rule
        const rule = SELECTION_RULES.find(
            (r) => r.taskType === task.type && r.complexity === task.complexity
        );

        if (!rule) {
            // Default fallback
            return this.createSelection(
                "gpt-4o-mini",
                [],
                "No matching rule found, using default"
            );
        }

        // Check if preferred model's provider is available
        const preferredConfig = this.getModelConfig(rule.preferredModel);
        if (
            preferredConfig &&
            this.enabledProviders.has(preferredConfig.provider)
        ) {
            return this.createSelection(
                rule.preferredModel,
                rule.fallbackModels.filter((m) => this.isModelAvailable(m)),
                `Selected for ${task.type} task with ${task.complexity} complexity`
            );
        }

        // Try fallbacks
        for (const fallback of rule.fallbackModels) {
            if (this.isModelAvailable(fallback)) {
                return this.createSelection(
                    fallback,
                    rule.fallbackModels.filter(
                        (m) => m !== fallback && this.isModelAvailable(m)
                    ),
                    `Fallback model - preferred ${rule.preferredModel} unavailable`
                );
            }
        }

        // Last resort
        return this.createSelection(
            "gpt-4o-mini",
            [],
            "No configured models available, using last resort"
        );
    }

    /**
     * Get the next fallback model if current fails
     */
    getNextFallback(
        currentModel: AIModel,
        attemptedModels: AIModel[]
    ): AIModel | null {
        const rule = SELECTION_RULES.find((r) => r.preferredModel === currentModel);
        if (!rule) return null;

        for (const fallback of rule.fallbackModels) {
            if (!attemptedModels.includes(fallback) && this.isModelAvailable(fallback)) {
                return fallback;
            }
        }

        return null;
    }

    /**
     * Check if a model is available (provider enabled)
     */
    isModelAvailable(model: AIModel): boolean {
        const config = this.getModelConfig(model);
        return config ? this.enabledProviders.has(config.provider) : false;
    }

    /**
     * Get available providers
     */
    getEnabledProviders(): string[] {
        return Array.from(this.enabledProviders);
    }

    private getModelConfig(model: AIModel): ModelConfig | undefined {
        // Import dynamically to avoid circular dependency
        const { MODEL_CONFIGS } = require("./types");
        return MODEL_CONFIGS[model];
    }

    private createSelection(
        model: AIModel,
        fallbacks: AIModel[],
        reason: string
    ): ModelSelection {
        const { MODEL_CONFIGS } = require("./types");
        return {
            model,
            config: MODEL_CONFIGS[model],
            fallbacks,
            reason,
        };
    }
}

// Export singleton instance
export const modelRouter = new ModelRouter();
