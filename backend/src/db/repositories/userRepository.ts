/**
 * User Repository
 * Data access layer for users (primarily for auth)
 * No business logic - pure CRUD operations
 */

import type { User, Organization } from "@subscore/common";
import prisma from "../client";

export interface CreateUserData {
  organizationId: string;
  email: string;
  hashedPassword: string;
  role?: "admin" | "member";
  firstName?: string;
  lastName?: string;
}

export interface UpdateUserData {
  email?: string;
  hashedPassword?: string;
  role?: "admin" | "member";
  firstName?: string;
  lastName?: string;
  lastLoginAt?: Date;
}

export class UserRepository {
  /**
   * Create a new user
   */
  async create(data: CreateUserData): Promise<User> {
    const user = await prisma.user.create({
      data: {
        ...data,
        role: data.role || "member",
      },
    });

    return this.mapToUser(user);
  }

  /**
   * Find user by ID
   */
  async findById(id: string): Promise<User | null> {
    const user = await prisma.user.findUnique({
      where: { id },
    });

    return user ? this.mapToUser(user) : null;
  }

  /**
   * Find user by email
   */
  async findByEmail(email: string): Promise<(User & { hashedPassword: string }) | null> {
    const user = await prisma.user.findUnique({
      where: { email },
    });

    if (!user) return null;

    return {
      ...this.mapToUser(user),
      hashedPassword: user.hashedPassword,
    };
  }

  /**
   * Find user by ID with organization data
   */
  async findByIdWithOrganization(
    id: string
  ): Promise<(User & { organization: Organization }) | null> {
    const user = await prisma.user.findUnique({
      where: { id },
      include: {
        organization: true,
      },
    });

    if (!user) return null;

    return {
      ...this.mapToUser(user),
      organization: {
        id: user.organization.id,
        name: user.organization.name,
        industry: user.organization.industry || undefined,
        annualRevenueBand: user.organization.annualRevenueBand || undefined,
        createdAt: user.organization.createdAt.toISOString(),
        updatedAt: user.organization.updatedAt.toISOString(),
      },
    };
  }

  /**
   * Update user
   */
  async update(id: string, data: UpdateUserData): Promise<User> {
    const user = await prisma.user.update({
      where: { id },
      data,
    });

    return this.mapToUser(user);
  }

  /**
   * Update last login time
   */
  async updateLastLogin(id: string): Promise<User> {
    return this.update(id, { lastLoginAt: new Date() });
  }

  /**
   * Delete user
   */
  async delete(id: string): Promise<void> {
    await prisma.user.delete({
      where: { id },
    });
  }

  /**
   * Check if email exists
   */
  async emailExists(email: string): Promise<boolean> {
    const count = await prisma.user.count({
      where: { email },
    });
    return count > 0;
  }

  /**
   * List users for an organization
   */
  async listByOrganization(organizationId: string): Promise<User[]> {
    const users = await prisma.user.findMany({
      where: { organizationId },
      orderBy: { createdAt: "desc" },
    });

    return users.map((u) => this.mapToUser(u));
  }

  /**
   * Map Prisma model to domain type
   */
  private mapToUser(prismaUser: any): User {
    return {
      id: prismaUser.id,
      organizationId: prismaUser.organizationId,
      email: prismaUser.email,
      role: prismaUser.role,
      firstName: prismaUser.firstName || undefined,
      lastName: prismaUser.lastName || undefined,
      createdAt: prismaUser.createdAt.toISOString(),
      lastLoginAt: prismaUser.lastLoginAt?.toISOString() || undefined,
    };
  }
}

// Export singleton instance
export const userRepository = new UserRepository();
