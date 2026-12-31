/**
 * Service Interfaces Index
 * Exports all service interface definitions
 */

export type {
    IContractService,
} from "./IContractService";

export type {
    IAuthService,
    JwtPayload,
    AuthTokens,
    PasswordValidationResult,
} from "./IAuthService";

export type {
    IAnalysisService,
    AnalysisProgress,
    JobStatus,
    AnalysisResult,
} from "./IAnalysisService";
