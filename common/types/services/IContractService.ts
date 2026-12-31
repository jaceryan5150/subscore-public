/**
 * Contract Service Interface
 * Defines the contract for contract-related business operations
 */

import type {
  Contract,
  Analysis,
  UploadContractResponse,
  ListContractsResponse,
  ContractDetailResponse,
} from "../domain";

export interface IContractService {
  /**
   * Upload a new contract file
   */
  upload(params: {
    file: Buffer;
    filename: string;
    mimeType: string;
    title: string;
    gcName?: string;
    projectName?: string;
    userId: string;
    organizationId: string;
  }): Promise<UploadContractResponse>;

  /**
   * Get contract by ID (with org scoping for security)
   */
  getById(
    contractId: string,
    organizationId: string
  ): Promise<ContractDetailResponse | null>;

  /**
   * List contracts for an organization with pagination
   */
  list(params: {
    organizationId: string;
    page?: number;
    limit?: number;
    status?: string;
  }): Promise<ListContractsResponse>;

  /**
   * Delete a contract and associated files
   */
  delete(contractId: string, organizationId: string): Promise<void>;

  /**
   * Start analysis on a contract (returns job ID)
   */
  analyze(contractId: string, organizationId: string): Promise<{ jobId: string }>;
}
