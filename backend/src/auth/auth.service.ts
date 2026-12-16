import { ForbiddenException, Injectable, UnauthorizedException } from '@nestjs/common';
import { betterAuth } from 'better-auth';
import { fromNodeHeaders } from 'better-auth/node';
import type { IncomingMessage } from 'node:http';
import { DatabaseService } from '../db/database.service.js';

export type ProjectRole = 'admin' | 'editor';

export interface AuthenticatedUser {
  id: string;
  email: string;
  name: string;
}

export interface ProjectMembership {
  organizationId: string;
  projectId: string;
  userId: string;
  role: ProjectRole;
}

function createBetterAuth(pool: DatabaseService['pool']) {
  return betterAuth({
    database: pool,
    emailAndPassword: {
      enabled: true,
    },
    secret: process.env.BETTER_AUTH_SECRET ?? 'pulse-dev-secret-change-in-production-min-32-chars',
    baseURL: process.env.BETTER_AUTH_URL ?? 'http://localhost:3000',
    trustedOrigins: [process.env.CMS_ORIGIN ?? 'http://localhost:3001', 'http://localhost:3000'],
  });
}

@Injectable()
export class AuthService {
  readonly auth: ReturnType<typeof createBetterAuth>;

  constructor(private readonly db: DatabaseService) {
    this.auth = createBetterAuth(this.db.pool);
  }

  async getSessionUser(req: IncomingMessage): Promise<AuthenticatedUser> {
    const session = await this.auth.api.getSession({
      headers: fromNodeHeaders(req.headers),
    });
    if (!session?.user) {
      throw new UnauthorizedException('Authentication required.');
    }
    return {
      id: session.user.id,
      email: session.user.email,
      name: session.user.name,
    };
  }

  async requireProjectRole(
    userId: string,
    projectId: string,
    allowedRoles: ProjectRole[] = ['admin', 'editor'],
  ): Promise<ProjectMembership> {
    const { rows } = await this.db.query<{
      organization_id: string;
      project_id: string;
      user_id: string;
      role: ProjectRole;
    }>(
      `SELECT organization_id, project_id, user_id, role
       FROM project_members
       WHERE project_id = $1 AND user_id = $2`,
      [projectId, userId],
    );

    const member = rows[0];
    if (!member) {
      throw new ForbiddenException('You do not have access to this project.');
    }
    if (!allowedRoles.includes(member.role)) {
      throw new ForbiddenException(`Role "${member.role}" is not permitted for this operation.`);
    }

    return {
      organizationId: member.organization_id,
      projectId: member.project_id,
      userId: member.user_id,
      role: member.role,
    };
  }
}
