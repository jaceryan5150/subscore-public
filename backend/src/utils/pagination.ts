/**
 * Pagination Utilities
 * Validates and sanitizes pagination parameters
 */

export interface PaginationParams {
  limit: number;
  offset: number;
}

export interface PaginationOptions {
  defaultLimit?: number;
  maxLimit?: number;
  minLimit?: number;
}

const DEFAULT_OPTIONS: Required<PaginationOptions> = {
  defaultLimit: 50,
  maxLimit: 500,
  minLimit: 1,
};

/**
 * Parse and validate pagination parameters from request query
 * Ensures values are within safe bounds to prevent abuse
 */
export function parsePagination(
  query: { limit?: string; offset?: string },
  options: PaginationOptions = {}
): PaginationParams {
  const opts = { ...DEFAULT_OPTIONS, ...options };

  // Parse limit with bounds checking
  let limit = parseInt(query.limit || "", 10);
  if (isNaN(limit) || limit < opts.minLimit) {
    limit = opts.defaultLimit;
  } else if (limit > opts.maxLimit) {
    limit = opts.maxLimit;
  }

  // Parse offset with bounds checking (must be non-negative)
  let offset = parseInt(query.offset || "", 10);
  if (isNaN(offset) || offset < 0) {
    offset = 0;
  }

  return { limit, offset };
}

/**
 * Validate sort parameters
 */
export function validateSort<T extends string>(
  sortBy: string | undefined,
  allowedFields: readonly T[],
  defaultSort: T
): T {
  if (!sortBy) {
    return defaultSort;
  }
  if (allowedFields.includes(sortBy as T)) {
    return sortBy as T;
  }
  return defaultSort;
}

/**
 * Validate sort order
 */
export function validateSortOrder(
  order: string | undefined,
  defaultOrder: "asc" | "desc" = "asc"
): "asc" | "desc" {
  if (order === "asc" || order === "desc") {
    return order;
  }
  return defaultOrder;
}
