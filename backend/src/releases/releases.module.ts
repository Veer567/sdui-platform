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
  Post,
  UseGuards,
} from '@nestjs/common';
import { getEffectiveMinSdk, validateScreen, type Screen } from '@pulse/contract';
import { AuthService, type AuthenticatedUser } from '../auth/auth.service.js';
import { CurrentUser, SessionGuard } from '../auth/project-auth.guard.js';
import { DatabaseService } from '../db/database.service.js';

export interface ReleaseRow {
  id: string;
  organization_id: string;
  project_id: string;
  application_id: string;
  token_set_id: string;
  note: string | null;
  created_by: string;
  created_at: string;
  is_active?: boolean;
}

@Injectable()
export class ReleasesService {
  constructor(
    private readonly db: DatabaseService,
    private readonly authService: AuthService,
  ) {}

  async createRelease(
    userId: string,
    applicationId: string,
    input: { targetEnvironmentId?: string; screenIds?: string[]; note?: string },
  ): Promise<ReleaseRow> {
    const targetEnvironmentId = input.targetEnvironmentId ?? '';
    const screenIds = input.screenIds ?? [];
    if (!targetEnvironmentId) {
      throw new BadRequestException('targetEnvironmentId is required.');
    }

    const envRes = await this.db.query<{
      id: string;
      organization_id: string;
      project_id: string;
      application_id: string;
      kind: 'development' | 'production';
    }>(
      `SELECT id, organization_id, project_id, application_id, kind
       FROM environments
       WHERE id = $1`,
      [targetEnvironmentId],
    );
    const env = envRes.rows[0];
    if (!env || env.application_id !== applicationId) {
      throw new NotFoundException('Target environment not found for application.');
    }

    // B-6: Editors may create releases in Development; Production is Admin only.
    const allowedRoles =
      env.kind === 'production' ? (['admin'] as const) : (['admin', 'editor'] as const);
    await this.authService.requireProjectRole(userId, env.project_id, [...allowedRoles]);

    return this.db.transaction(async (client) => {
      // Pin latest token set for the project (B-4)
      const tokRes = await client.query<{ id: string }>(
        `SELECT id FROM token_sets WHERE project_id = $1 ORDER BY version DESC LIMIT 1`,
        [env.project_id],
      );
      const tokenSet = tokRes.rows[0];
      if (!tokenSet) {
        throw new BadRequestException('Project has no token set.');
      }

      // Current active release in target environment for carry-over (B-4)
      const ptrRes = await client.query<{ release_id: string }>(
        `SELECT release_id FROM environment_pointers WHERE environment_id = $1`,
        [env.id],
      );
      const activeReleaseId = ptrRes.rows[0]?.release_id;

      const selectedSet = new Set(screenIds);
      const includedVersionIds: string[] = [];

      // Create new immutable screen versions for selected screens
      for (const screenId of selectedSet) {
        const scrRes = await client.query<{
          id: string;
          slug: string;
          application_id: string;
        }>(`SELECT id, slug, application_id FROM screens WHERE id = $1`, [screenId]);
        const scr = scrRes.rows[0];
        if (!scr || scr.application_id !== applicationId) {
          throw new BadRequestException(
            `Screen "${screenId}" does not belong to this application.`,
          );
        }

        const draftRes = await client.query<{ content: Screen }>(
          `SELECT content FROM screen_drafts WHERE screen_id = $1`,
          [screenId],
        );
        const draft = draftRes.rows[0];
        if (!draft) {
          throw new BadRequestException(`Screen "${scr.slug}" has no saved draft.`);
        }

        const validation = validateScreen(draft.content);
        if (!validation.valid) {
          throw new BadRequestException({
            message: `Screen "${scr.slug}" failed contract validation.`,
            issues: validation.issues,
          });
        }
        if (draft.content.screenId !== scr.slug) {
          throw new BadRequestException(
            `Draft screenId ("${draft.content.screenId}") must match slug ("${scr.slug}") (C-13).`,
          );
        }

        const numRes = await client.query<{ max_num: number | null }>(
          `SELECT MAX(number) AS max_num FROM screen_versions WHERE screen_id = $1`,
          [screenId],
        );
        const nextNum = (numRes.rows[0]?.max_num ?? 0) + 1;
        const versionId = `sv_${randomUUID()}`;
        const rootMinSdk = getEffectiveMinSdk(draft.content.root) ?? '1.0.0';

        await client.query(
          `INSERT INTO screen_versions
             (id, organization_id, project_id, screen_id, number, content, schema_version, min_sdk, created_by)
           VALUES ($1, $2, $3, $4, $5, $6::jsonb, $7, $8, $9)`,
          [
            versionId,
            env.organization_id,
            env.project_id,
            screenId,
            nextNum,
            JSON.stringify(draft.content),
            draft.content.schemaVersion,
            rootMinSdk,
            userId,
          ],
        );
        includedVersionIds.push(versionId);
      }

      // Carry over unselected screens from target environment's active release (B-4)
      if (activeReleaseId) {
        const carryRes = await client.query<{
          screen_version_id: string;
          screen_id: string;
        }>(
          `SELECT rs.screen_version_id, sv.screen_id
           FROM release_screens rs
           INNER JOIN screen_versions sv ON sv.id = rs.screen_version_id
           WHERE rs.release_id = $1`,
          [activeReleaseId],
        );
        for (const row of carryRes.rows) {
          if (!selectedSet.has(row.screen_id)) {
            includedVersionIds.push(row.screen_version_id);
          }
        }
      }

      if (includedVersionIds.length === 0) {
        throw new BadRequestException('A release must include at least one screen.');
      }

      const releaseId = `rel_${randomUUID()}`;
      const relRes = await client.query<ReleaseRow>(
        `INSERT INTO releases
           (id, organization_id, project_id, application_id, token_set_id, note, created_by)
         VALUES ($1, $2, $3, $4, $5, $6, $7)
         RETURNING id, organization_id, project_id, application_id, token_set_id, note, created_by, created_at`,
        [
          releaseId,
          env.organization_id,
          env.project_id,
          applicationId,
          tokenSet.id,
          input.note ?? null,
          userId,
        ],
      );

      for (const svId of includedVersionIds) {
        await client.query(
          `INSERT INTO release_screens (release_id, screen_version_id, organization_id, project_id)
           VALUES ($1, $2, $3, $4)`,
          [releaseId, svId, env.organization_id, env.project_id],
        );
      }

      await client.query(
        `INSERT INTO environment_pointers (environment_id, organization_id, project_id, release_id, updated_by, updated_at)
         VALUES ($1, $2, $3, $4, $5, now())
         ON CONFLICT (environment_id)
         DO UPDATE SET release_id = EXCLUDED.release_id, updated_by = EXCLUDED.updated_by, updated_at = now()`,
        [env.id, env.organization_id, env.project_id, releaseId, userId],
      );

      await client.query(
        `INSERT INTO publish_history (id, organization_id, project_id, environment_id, release_id, action, actor)
         VALUES ($1, $2, $3, $4, $5, 'publish', $6)`,
        [`ph_${randomUUID()}`, env.organization_id, env.project_id, env.id, releaseId, userId],
      );

      return relRes.rows[0]!;
    });
  }

  async listReleases(userId: string, environmentId: string): Promise<ReleaseRow[]> {
    const env = await this.getEnvironment(environmentId);
    await this.authService.requireProjectRole(userId, env.project_id, ['admin', 'editor']);

    const { rows } = await this.db.query<ReleaseRow>(
      `SELECT r.id, r.organization_id, r.project_id, r.application_id,
              r.token_set_id, r.note, r.created_by, r.created_at,
              (ep.release_id = r.id) AS is_active
       FROM releases r
       LEFT JOIN environment_pointers ep
         ON ep.environment_id = $1 AND ep.release_id = r.id
       WHERE r.application_id = $2
       ORDER BY r.created_at DESC`,
      [environmentId, env.application_id],
    );
    return rows;
  }

  async activateRelease(
    userId: string,
    environmentId: string,
    releaseId: string,
  ): Promise<{ environmentId: string; releaseId: string; action: 'publish' | 'rollback' }> {
    if (!releaseId) {
      throw new BadRequestException('releaseId is required.');
    }

    const env = await this.getEnvironment(environmentId);
    // B-6: Production promote/rollback is Admin only.
    const allowedRoles =
      env.kind === 'production' ? (['admin'] as const) : (['admin', 'editor'] as const);
    await this.authService.requireProjectRole(userId, env.project_id, [...allowedRoles]);

    return this.db.transaction(async (client) => {
      const targetRes = await client.query<{
        id: string;
        application_id: string;
        created_at: Date;
      }>(`SELECT id, application_id, created_at FROM releases WHERE id = $1`, [releaseId]);
      const target = targetRes.rows[0];
      if (!target || target.application_id !== env.application_id) {
        throw new NotFoundException('Release not found for this application.');
      }

      const currentRes = await client.query<{ created_at: Date }>(
        `SELECT r.created_at
         FROM environment_pointers ep
         INNER JOIN releases r ON r.id = ep.release_id
         WHERE ep.environment_id = $1`,
        [env.id],
      );
      const current = currentRes.rows[0];
      const action: 'publish' | 'rollback' =
        current && target.created_at < current.created_at ? 'rollback' : 'publish';

      await client.query(
        `INSERT INTO environment_pointers (environment_id, organization_id, project_id, release_id, updated_by, updated_at)
         VALUES ($1, $2, $3, $4, $5, now())
         ON CONFLICT (environment_id)
         DO UPDATE SET release_id = EXCLUDED.release_id, updated_by = EXCLUDED.updated_by, updated_at = now()`,
        [env.id, env.organization_id, env.project_id, releaseId, userId],
      );

      await client.query(
        `INSERT INTO publish_history (id, organization_id, project_id, environment_id, release_id, action, actor)
         VALUES ($1, $2, $3, $4, $5, $6, $7)`,
        [
          `ph_${randomUUID()}`,
          env.organization_id,
          env.project_id,
          env.id,
          releaseId,
          action,
          userId,
        ],
      );

      return { environmentId: env.id, releaseId, action };
    });
  }

  private async getEnvironment(environmentId: string): Promise<{
    id: string;
    organization_id: string;
    project_id: string;
    application_id: string;
    kind: 'development' | 'production';
  }> {
    const { rows } = await this.db.query<{
      id: string;
      organization_id: string;
      project_id: string;
      application_id: string;
      kind: 'development' | 'production';
    }>(
      `SELECT id, organization_id, project_id, application_id, kind
       FROM environments WHERE id = $1`,
      [environmentId],
    );
    if (!rows[0]) {
      throw new NotFoundException('Environment not found.');
    }
    return rows[0];
  }
}

@Controller('v1')
@UseGuards(SessionGuard)
export class ReleasesController {
  constructor(private readonly service: ReleasesService) {}

  @Post('applications/:applicationId/releases')
  createRelease(
    @CurrentUser() user: AuthenticatedUser,
    @Param('applicationId') applicationId: string,
    @Body() body: { targetEnvironmentId?: string; screenIds?: string[]; note?: string },
  ): Promise<ReleaseRow> {
    return this.service.createRelease(user.id, applicationId, body);
  }

  @Get('environments/:environmentId/releases')
  listReleases(
    @CurrentUser() user: AuthenticatedUser,
    @Param('environmentId') environmentId: string,
  ): Promise<ReleaseRow[]> {
    return this.service.listReleases(user.id, environmentId);
  }

  @Post('environments/:environmentId/activate')
  activateRelease(
    @CurrentUser() user: AuthenticatedUser,
    @Param('environmentId') environmentId: string,
    @Body() body: { releaseId?: string },
  ): Promise<{ environmentId: string; releaseId: string; action: 'publish' | 'rollback' }> {
    return this.service.activateRelease(user.id, environmentId, body.releaseId ?? '');
  }
}

@Module({
  controllers: [ReleasesController],
  providers: [ReleasesService],
  exports: [ReleasesService],
})
export class ReleasesModule {}
