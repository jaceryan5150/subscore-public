/**
 * Ruleset Repository
 * Data access layer for rulesets
 * Handles versioned rule collections
 */

import type { Ruleset, Rule } from "@subscore/common";
import prisma from "../client";

export interface CreateRulesetData {
  version: string;
  name: string;
  rules: Rule[];
  status?: "draft" | "active" | "deprecated";
  createdBy?: string;
  notes?: string;
}

export interface UpdateRulesetData {
  name?: string;
  status?: "draft" | "active" | "deprecated";
  notes?: string;
}

export class RulesetRepository {
  /**
   * Create a new ruleset
   */
  async create(data: CreateRulesetData): Promise<Ruleset> {
    const rulesJson = JSON.stringify(data.rules);

    const ruleset = await prisma.ruleset.create({
      data: {
        version: data.version,
        name: data.name,
        rulesJson,
        status: data.status || "draft",
        createdBy: data.createdBy,
        notes: data.notes,
      },
    });

    return this.mapToRuleset(ruleset);
  }

  /**
   * Find ruleset by ID
   */
  async findById(id: string): Promise<Ruleset | null> {
    const ruleset = await prisma.ruleset.findUnique({
      where: { id },
    });

    return ruleset ? this.mapToRuleset(ruleset) : null;
  }

  /**
   * Find ruleset by version
   */
  async findByVersion(version: string): Promise<Ruleset | null> {
    const ruleset = await prisma.ruleset.findUnique({
      where: { version },
    });

    return ruleset ? this.mapToRuleset(ruleset) : null;
  }

  /**
   * Find the active ruleset
   */
  async findActive(): Promise<Ruleset | null> {
    const ruleset = await prisma.ruleset.findFirst({
      where: { status: "active" },
      orderBy: { createdAt: "desc" },
    });

    return ruleset ? this.mapToRuleset(ruleset) : null;
  }

  /**
   * List all rulesets
   */
  async list(options?: {
    status?: "draft" | "active" | "deprecated";
    limit?: number;
    offset?: number;
  }): Promise<{
    rulesets: Ruleset[];
    total: number;
  }> {
    const { status, limit = 20, offset = 0 } = options || {};

    const where = status ? { status } : {};

    const [rulesets, total] = await Promise.all([
      prisma.ruleset.findMany({
        where,
        orderBy: { createdAt: "desc" },
        take: limit,
        skip: offset,
      }),
      prisma.ruleset.count({ where }),
    ]);

    return {
      rulesets: rulesets.map((r) => this.mapToRuleset(r)),
      total,
    };
  }

  /**
   * Update ruleset
   */
  async update(id: string, data: UpdateRulesetData): Promise<Ruleset> {
    const ruleset = await prisma.ruleset.update({
      where: { id },
      data,
    });

    return this.mapToRuleset(ruleset);
  }

  /**
   * Activate a ruleset (and deactivate others)
   */
  async activate(version: string): Promise<Ruleset> {
    // Deactivate all active rulesets
    await prisma.ruleset.updateMany({
      where: { status: "active" },
      data: { status: "deprecated" },
    });

    // Activate the target ruleset
    const ruleset = await prisma.ruleset.update({
      where: { version },
      data: { status: "active" },
    });

    return this.mapToRuleset(ruleset);
  }

  /**
   * Delete ruleset
   */
  async delete(id: string): Promise<void> {
    await prisma.ruleset.delete({
      where: { id },
    });
  }

  /**
   * Map Prisma model to domain type
   */
  private mapToRuleset(prismaRuleset: any): Ruleset {
    // Parse rules JSON
    const rules: Rule[] = JSON.parse(prismaRuleset.rulesJson);

    return {
      id: prismaRuleset.id,
      version: prismaRuleset.version,
      name: prismaRuleset.name,
      rulesJson: prismaRuleset.rulesJson,
      status: prismaRuleset.status,
      createdBy: prismaRuleset.createdBy,
      createdAt: prismaRuleset.createdAt.toISOString(),
      notes: prismaRuleset.notes,
    };
  }

  /**
   * Get parsed rules from a ruleset
   */
  getRules(ruleset: Ruleset): Rule[] {
    return JSON.parse(ruleset.rulesJson);
  }
}

// Export singleton instance
export const rulesetRepository = new RulesetRepository();
