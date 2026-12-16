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
  Put,
  UseGuards,
} from '@nestjs/common';
import { validateScreen, type ValidationResult } from '@pulse/contract';
import { AuthService, type AuthenticatedUser } from '../auth/auth.service.js';
import { CurrentUser, SessionGuard } from '../auth/project-auth.guard.js';
import { DatabaseService } from '../db/database.service.js';

export interface ScreenDraftRow {
  screen_id: string;
  organization_id: string;
  project_id: string;
  content: Record<string, unknown>;
  updated_by: string;
  updated_at: string;
}

@Injectable()
export class DraftsService {
  constructor(
    private readonly db: DatabaseService,
    private readonly authService: AuthService,
  ) {}

  validateContent(content: unknown): ValidationResult {
    return validateScreen(content);
  }

  async getDraft(userId: string, screenId: string): Promise<ScreenDraftRow> {
    const screen = await this.getScreen(screenId);
    await this.authService.requireProjectRole(userId, screen.project_id, ['admin', 'editor']);

    const { rows } = await this.db.query<ScreenDraftRow>(
      `SELECT screen_id, organization_id, project_id, content, updated_by, updated_at
       FROM screen_drafts
       WHERE screen_id = $1`,
      [screenId],
    );
    if (!rows[0]) {
      throw new NotFoundException('Draft not found for this screen.');
    }
    return rows[0];
  }

  async saveDraft(userId: string, screenId: string, content: unknown): Promise<ScreenDraftRow> {
    const screen = await this.getScreen(screenId);
    await this.authService.requireProjectRole(userId, screen.project_id, ['admin', 'editor']);

    const validation = validateScreen(content);
    if (!validation.valid) {
      throw new BadRequestException({
        message: 'Screen draft failed contract validation.',
        issues: validation.issues,
      });
    }

    const parsed = content as { screenId?: unknown };
    if (parsed.screenId !== screen.slug) {
      throw new BadRequestException(
        `Draft screenId ("${String(parsed.screenId)}") must match screen slug ("${screen.slug}") (C-13).`,
      );
    }

    const { rows } = await this.db.query<ScreenDraftRow>(
      `INSERT INTO screen_drafts (screen_id, organization_id, project_id, content, updated_by, updated_at)
       VALUES ($1, $2, $3, $4::jsonb, $5, now())
       ON CONFLICT (screen_id)
       DO UPDATE SET content = EXCLUDED.content, updated_by = EXCLUDED.updated_by, updated_at = now()
       RETURNING screen_id, organization_id, project_id, content, updated_by, updated_at`,
      [screen.id, screen.organization_id, screen.project_id, JSON.stringify(content), userId],
    );
    return rows[0]!;
  }

  private async getScreen(screenId: string): Promise<{
    id: string;
    organization_id: string;
    project_id: string;
    slug: string;
  }> {
    const { rows } = await this.db.query<{
      id: string;
      organization_id: string;
      project_id: string;
      slug: string;
    }>(`SELECT id, organization_id, project_id, slug FROM screens WHERE id = $1`, [screenId]);
    if (!rows[0]) {
      throw new NotFoundException('Screen not found.');
    }
    return rows[0];
  }
}

@Controller('v1/screens')
@UseGuards(SessionGuard)
export class DraftsController {
  constructor(private readonly service: DraftsService) {}

  @Post('validate')
  validate(@Body() body: { content?: unknown }): ValidationResult {
    return this.service.validateContent(body.content);
  }

  @Get(':screenId/draft')
  getDraft(
    @CurrentUser() user: AuthenticatedUser,
    @Param('screenId') screenId: string,
  ): Promise<ScreenDraftRow> {
    return this.service.getDraft(user.id, screenId);
  }

  @Put(':screenId/draft')
  saveDraft(
    @CurrentUser() user: AuthenticatedUser,
    @Param('screenId') screenId: string,
    @Body() body: { content?: unknown },
  ): Promise<ScreenDraftRow> {
    return this.service.saveDraft(user.id, screenId, body.content);
  }
}

@Module({
  controllers: [DraftsController],
  providers: [DraftsService],
  exports: [DraftsService],
})
export class DraftsModule {}
