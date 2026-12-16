import { randomUUID } from 'node:crypto';
import {
  BadRequestException,
  Body,
  ConflictException,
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

const SLUG_RE = /^[a-z0-9]+(?:-[a-z0-9]+)*$/;

export interface ScreenRow {
  id: string;
  organization_id: string;
  project_id: string;
  application_id: string;
  slug: string;
  created_at: string;
}

@Injectable()
export class ScreensService {
  constructor(
    private readonly db: DatabaseService,
    private readonly authService: AuthService,
  ) {}

  async list(userId: string, applicationId: string): Promise<ScreenRow[]> {
    const app = await this.getApplication(applicationId);
    await this.authService.requireProjectRole(userId, app.project_id, ['admin', 'editor']);
    const { rows } = await this.db.query<ScreenRow>(
      `SELECT id, organization_id, project_id, application_id, slug, created_at
       FROM screens
       WHERE application_id = $1
       ORDER BY created_at ASC`,
      [applicationId],
    );
    return rows;
  }

  async create(userId: string, applicationId: string, slug: string): Promise<ScreenRow> {
    if (!slug || slug.length > 128 || !SLUG_RE.test(slug)) {
      throw new BadRequestException('slug must be a lowercase slug (e.g. "home" or "tech-fest").');
    }
    const app = await this.getApplication(applicationId);
    await this.authService.requireProjectRole(userId, app.project_id, ['admin', 'editor']);

    const existing = await this.db.query<{ id: string }>(
      `SELECT id FROM screens WHERE application_id = $1 AND slug = $2`,
      [applicationId, slug],
    );
    if (existing.rows[0]) {
      throw new ConflictException(`Screen with slug "${slug}" already exists.`);
    }

    const id = `scr_${randomUUID()}`;
    const { rows } = await this.db.query<ScreenRow>(
      `INSERT INTO screens (id, organization_id, project_id, application_id, slug)
       VALUES ($1, $2, $3, $4, $5)
       RETURNING id, organization_id, project_id, application_id, slug, created_at`,
      [id, app.organization_id, app.project_id, app.id, slug],
    );
    return rows[0]!;
  }

  private async getApplication(applicationId: string): Promise<{
    id: string;
    organization_id: string;
    project_id: string;
  }> {
    const { rows } = await this.db.query<{
      id: string;
      organization_id: string;
      project_id: string;
    }>(`SELECT id, organization_id, project_id FROM applications WHERE id = $1`, [applicationId]);
    if (!rows[0]) {
      throw new NotFoundException('Application not found.');
    }
    return rows[0];
  }
}

@Controller('v1/applications/:applicationId/screens')
@UseGuards(SessionGuard)
export class ScreensController {
  constructor(private readonly service: ScreensService) {}

  @Get()
  list(
    @CurrentUser() user: AuthenticatedUser,
    @Param('applicationId') applicationId: string,
  ): Promise<ScreenRow[]> {
    return this.service.list(user.id, applicationId);
  }

  @Post()
  create(
    @CurrentUser() user: AuthenticatedUser,
    @Param('applicationId') applicationId: string,
    @Body() body: { slug?: string },
  ): Promise<ScreenRow> {
    return this.service.create(user.id, applicationId, body.slug ?? '');
  }
}

@Module({
  controllers: [ScreensController],
  providers: [ScreensService],
  exports: [ScreensService],
})
export class ScreensModule {}
