/**
 * Contract Repository
 * Data access layer for contracts
 * No business logic - pure CRUD operations
 */

import type { Contract } from "@subscore/common";
import prisma from "../client";

export interface CreateContractData {
  organizationId: string;
  uploadedByUserId: string;
  title: string;
  gcName?: string;
  projectName?: string;
  sourceFileUrl: string;
  fileType: string;
  fileSizeBytes: number;
}

export interface UpdateContractData {
  title?: string;
  gcName?: string;
  projectName?: string;
  status?: string;
}

export interface ListContractsOptions {
  organizationId: string;
  status?: string;
  limit?: number;
  offset?: number;
}

export class ContractRepository {
  /**
   * Create a new contract
   */
  async create(data: CreateContractData): Promise<Contract> {
    const contract = await prisma.contract.create({
      data: {
        ...data,
        status: "not_started",
      },
    });

    return this.mapToContract(contract);
  }

  /**
   * Find contract by ID
   */
  async findById(id: string): Promise<Contract | null> {
    const contract = await prisma.contract.findUnique({
      where: { id },
    });

    return contract ? this.mapToContract(contract) : null;
  }

  /**
   * Find contract by ID with org scoping (for security)
   */
  async findByIdForOrg(
    id: string,
    organizationId: string
  ): Promise<Contract | null> {
    const contract = await prisma.contract.findFirst({
      where: {
        id,
        organizationId,
      },
    });

    return contract ? this.mapToContract(contract) : null;
  }

  /**
   * List contracts for an organization (simple version)
   */
  async listByOrganization(organizationId: string): Promise<Contract[]> {
    const contracts = await prisma.contract.findMany({
      where: { organizationId },
      orderBy: { createdAt: "desc" },
    });

    return contracts.map((c) => this.mapToContract(c));
  }

  /**
   * List contracts for an organization with options
   */
  async list(options: ListContractsOptions): Promise<{
    contracts: Contract[];
    total: number;
  }> {
    const { organizationId, status, limit = 20, offset = 0 } = options;

    const where = {
      organizationId,
      ...(status && { status }),
    };

    const [contracts, total] = await Promise.all([
      prisma.contract.findMany({
        where,
        orderBy: { createdAt: "desc" },
        take: limit,
        skip: offset,
      }),
      prisma.contract.count({ where }),
    ]);

    return {
      contracts: contracts.map((c) => this.mapToContract(c)),
      total,
    };
  }

  /**
   * Update contract
   */
  async update(id: string, data: UpdateContractData): Promise<Contract> {
    const contract = await prisma.contract.update({
      where: { id },
      data,
    });

    return this.mapToContract(contract);
  }

  /**
   * Delete contract
   */
  async delete(id: string): Promise<void> {
    await prisma.contract.delete({
      where: { id },
    });
  }

  /**
   * Update contract status
   */
  async updateStatus(id: string, status: string): Promise<Contract> {
    const contract = await prisma.contract.update({
      where: { id },
      data: { status },
    });

    return this.mapToContract(contract);
  }

  /**
   * Map Prisma model to domain type
   */
  private mapToContract(prismaContract: any): Contract {
    return {
      id: prismaContract.id,
      organizationId: prismaContract.organizationId,
      uploadedByUserId: prismaContract.uploadedByUserId,
      title: prismaContract.title,
      gcName: prismaContract.gcName,
      projectName: prismaContract.projectName,
      status: prismaContract.status,
      sourceFileUrl: prismaContract.sourceFileUrl,
      fileType: prismaContract.fileType,
      fileSizeBytes: prismaContract.fileSizeBytes,
      createdAt: prismaContract.createdAt.toISOString(),
      updatedAt: prismaContract.updatedAt.toISOString(),
    };
  }
}

// Export singleton instance
export const contractRepository = new ContractRepository();
