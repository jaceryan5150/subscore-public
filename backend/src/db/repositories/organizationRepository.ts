/**
 * Organization Repository
 * Data access layer for organizations
 * No business logic - pure CRUD operations
 */

import type { Organization } from "@subscore/common";
import prisma from "../client";

export interface CreateOrganizationData {
  name: string;
  industry?: string;
  annualRevenueBand?: string;
}

export interface UpdateOrganizationData {
  name?: string;
  industry?: string;
  annualRevenueBand?: string;
}

export class OrganizationRepository {
  /**
   * Create a new organization
   */
  async create(data: CreateOrganizationData): Promise<Organization> {
    const organization = await prisma.organization.create({
      data,
    });

    return this.mapToOrganization(organization);
  }

  /**
   * Find organization by ID
   */
  async findById(id: string): Promise<Organization | null> {
    const organization = await prisma.organization.findUnique({
      where: { id },
    });

    return organization ? this.mapToOrganization(organization) : null;
  }

  /**
   * Update organization
   */
  async update(id: string, data: UpdateOrganizationData): Promise<Organization> {
    const organization = await prisma.organization.update({
      where: { id },
      data,
    });

    return this.mapToOrganization(organization);
  }

  /**
   * Delete organization
   */
  async delete(id: string): Promise<void> {
    await prisma.organization.delete({
      where: { id },
    });
  }

  /**
   * Map Prisma model to domain type
   */
  private mapToOrganization(prismaOrganization: any): Organization {
    return {
      id: prismaOrganization.id,
      name: prismaOrganization.name,
      industry: prismaOrganization.industry,
      annualRevenueBand: prismaOrganization.annualRevenueBand,
      createdAt: prismaOrganization.createdAt.toISOString(),
      updatedAt: prismaOrganization.updatedAt.toISOString(),
    };
  }
}

// Export singleton instance
export const organizationRepository = new OrganizationRepository();
