import { randomUUID } from 'node:crypto';
import {
  BadRequestException,
  Body,
  Controller,
  Get,
  Injectable,
  Module,
  NotFoundException,
  Param,
  Put,
  UseGuards,
} from '@nestjs/common';
import { validateTokenSet } from '@pulse/contract';
import { AuthService, type AuthenticatedUser } from '../auth/auth.service.js';
import { CurrentUser, SessionGuard } from '../auth/project-auth.guard.js';
import { DatabaseService } from '../db/database.service.js';

export interface TokenSetRow {
  id: string;
  organization_id: string;
  project_id: string;
  version: number;
  content: Record<string, unknown>;
  created_at: string;
}

@Injectable()
export class TokensService {
  constructor(
    private readonly db: DatabaseService,
    private readonly authService: AuthService,
  ) {}

  async getLatest(userId: string, projectId: string): Promise<TokenSetRow> {
    await this.authService.requireProjectRole(userId, projectId, ['admin', 'editor']);
    const { rows } = await this.db.query<TokenSetRow>(
      `SELECT id, organization_id, project_id, version, content, created_at
       FROM token_sets
       WHERE project_id = $1
       ORDER BY version DESC
       LIMIT 1`,
      [projectId],
    );
    if (!rows[0]) {
      throw new NotFoundException('No token set found for project.');
    }
    return rows[0];
  }

  async update(userId: string, projectId: string, content: unknown): Promise<TokenSetRow> {
    const membership = await this.authService.requireProjectRole(userId, projectId, [
      'admin',
      'editor',
    ]);
    const validation = validateTokenSet(content);
    if (!validation.valid) {
      throw new BadRequestException({
        message: 'Token set validation failed.',
        issues: validation.issues,
      });
    }

    return this.db.transaction(async (client) => {
      const maxRes = await client.query<{ max_ver: number | null }>(
        `SELECT MAX(version) AS max_ver FROM token_sets WHERE project_id = $1`,
        [projectId],
      );
      const nextVersion = (maxRes.rows[0]?.max_ver ?? 0) + 1;
      const id = `tok_${randomUUID()}`;
      const { rows } = await client.query<TokenSetRow>(
        `INSERT INTO token_sets (id, organization_id, project_id, version, content)
         VALUES ($1, $2, $3, $4, $5::jsonb)
         RETURNING id, organization_id, project_id, version, content, created_at`,
        [id, membership.organizationId, membership.projectId, nextVersion, JSON.stringify(content)],
      );
      return rows[0]!;
    });
  }
}

@Controller('v1/projects/:projectId/tokens')
@UseGuards(SessionGuard)
export class TokensController {
  constructor(private readonly service: TokensService) {}

  @Get()
  getLatest(
    @CurrentUser() user: AuthenticatedUser,
    @Param('projectId') projectId: string,
  ): Promise<TokenSetRow> {
    return this.service.getLatest(user.id, projectId);
  }

  @Put()
  update(
    @CurrentUser() user: AuthenticatedUser,
    @Param('projectId') projectId: string,
    @Body() body: { content?: unknown },
  ): Promise<TokenSetRow> {
    return this.service.update(user.id, projectId, body.content);
  }
}

@Module({
  controllers: [TokensController],
  providers: [TokensService],
  exports: [TokensService],
})
export class TokensModule {}
