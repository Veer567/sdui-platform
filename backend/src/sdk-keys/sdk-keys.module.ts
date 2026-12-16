import { randomBytes, randomUUID } from 'node:crypto';
import {
  Controller,
  Get,
  Injectable,
  Module,
  NotFoundException,
  Param,
  Post,
  UseGuards,
} from '@nestjs/common';
import { AuthService, type AuthenticatedUser } from '../auth/auth.service.js';
import { CurrentUser, SessionGuard } from '../auth/project-auth.guard.js';
import { DatabaseService } from '../db/database.service.js';

export interface SdkKeyRow {
  id: string;
  organization_id: string;
  project_id: string;
  environment_id: string;
  key: string;
  status: 'active' | 'revoked';
  created_at: string;
  last_used_at: string | null;
  revoked_at: string | null;
}

@Injectable()
export class SdkKeysService {
  constructor(
    private readonly db: DatabaseService,
    private readonly authService: AuthService,
  ) {}

  async list(userId: string, environmentId: string): Promise<SdkKeyRow[]> {
    const env = await this.getEnvironment(environmentId);
    await this.authService.requireProjectRole(userId, env.project_id, ['admin', 'editor']);
    const { rows } = await this.db.query<SdkKeyRow>(
      `SELECT id, organization_id, project_id, environment_id, key, status,
              created_at, last_used_at, revoked_at
       FROM sdk_keys
       WHERE environment_id = $1
       ORDER BY created_at DESC`,
      [environmentId],
    );
    return rows;
  }

  async create(userId: string, environmentId: string): Promise<SdkKeyRow> {
    const env = await this.getEnvironment(environmentId);
    await this.authService.requireProjectRole(userId, env.project_id, ['admin', 'editor']);

    const id = `key_${randomUUID()}`;
    const prefix = env.kind === 'production' ? 'pk_prod_' : 'pk_dev_';
    const key = `${prefix}${randomBytes(16).toString('hex')}`;

    const { rows } = await this.db.query<SdkKeyRow>(
      `INSERT INTO sdk_keys (id, organization_id, project_id, environment_id, key, status)
       VALUES ($1, $2, $3, $4, $5, 'active')
       RETURNING id, organization_id, project_id, environment_id, key, status,
                 created_at, last_used_at, revoked_at`,
      [id, env.organization_id, env.project_id, env.id, key],
    );
    return rows[0]!;
  }

  async revoke(userId: string, keyId: string): Promise<SdkKeyRow> {
    const existing = await this.db.query<{ project_id: string }>(
      `SELECT project_id FROM sdk_keys WHERE id = $1`,
      [keyId],
    );
    const row = existing.rows[0];
    if (!row) {
      throw new NotFoundException('SDK key not found.');
    }
    await this.authService.requireProjectRole(userId, row.project_id, ['admin', 'editor']);

    const { rows } = await this.db.query<SdkKeyRow>(
      `UPDATE sdk_keys
       SET status = 'revoked', revoked_at = COALESCE(revoked_at, now())
       WHERE id = $1
       RETURNING id, organization_id, project_id, environment_id, key, status,
                 created_at, last_used_at, revoked_at`,
      [keyId],
    );
    return rows[0]!;
  }

  private async getEnvironment(environmentId: string): Promise<{
    id: string;
    organization_id: string;
    project_id: string;
    kind: 'development' | 'production';
  }> {
    const { rows } = await this.db.query<{
      id: string;
      organization_id: string;
      project_id: string;
      kind: 'development' | 'production';
    }>(`SELECT id, organization_id, project_id, kind FROM environments WHERE id = $1`, [
      environmentId,
    ]);
    if (!rows[0]) {
      throw new NotFoundException('Environment not found.');
    }
    return rows[0];
  }
}

@Controller('v1')
@UseGuards(SessionGuard)
export class SdkKeysController {
  constructor(private readonly service: SdkKeysService) {}

  @Get('environments/:environmentId/keys')
  list(
    @CurrentUser() user: AuthenticatedUser,
    @Param('environmentId') environmentId: string,
  ): Promise<SdkKeyRow[]> {
    return this.service.list(user.id, environmentId);
  }

  @Post('environments/:environmentId/keys')
  create(
    @CurrentUser() user: AuthenticatedUser,
    @Param('environmentId') environmentId: string,
  ): Promise<SdkKeyRow> {
    return this.service.create(user.id, environmentId);
  }

  @Post('keys/:keyId/revoke')
  revoke(
    @CurrentUser() user: AuthenticatedUser,
    @Param('keyId') keyId: string,
  ): Promise<SdkKeyRow> {
    return this.service.revoke(user.id, keyId);
  }
}

@Module({
  controllers: [SdkKeysController],
  providers: [SdkKeysService],
  exports: [SdkKeysService],
})
export class SdkKeysModule {}
