import {
  Controller,
  Get,
  Injectable,
  Module,
  NotFoundException,
  Param,
  UseGuards,
} from '@nestjs/common';
import { AuthService, type AuthenticatedUser } from '../auth/auth.service.js';
import { CurrentUser, SessionGuard } from '../auth/project-auth.guard.js';
import { DatabaseService } from '../db/database.service.js';

export interface PublishHistoryRow {
  id: string;
  organization_id: string;
  project_id: string;
  environment_id: string;
  release_id: string;
  action: 'publish' | 'rollback';
  actor: string;
  at: string;
}

@Injectable()
export class PublishHistoryService {
  constructor(
    private readonly db: DatabaseService,
    private readonly authService: AuthService,
  ) {}

  async listByEnvironment(userId: string, environmentId: string): Promise<PublishHistoryRow[]> {
    const envRes = await this.db.query<{ project_id: string }>(
      `SELECT project_id FROM environments WHERE id = $1`,
      [environmentId],
    );
    const env = envRes.rows[0];
    if (!env) {
      throw new NotFoundException('Environment not found.');
    }
    await this.authService.requireProjectRole(userId, env.project_id, ['admin', 'editor']);

    const { rows } = await this.db.query<PublishHistoryRow>(
      `SELECT id, organization_id, project_id, environment_id, release_id, action, actor, at
       FROM publish_history
       WHERE environment_id = $1
       ORDER BY at DESC`,
      [environmentId],
    );
    return rows;
  }
}

@Controller('v1/environments/:environmentId/publish-history')
@UseGuards(SessionGuard)
export class PublishHistoryController {
  constructor(private readonly service: PublishHistoryService) {}

  @Get()
  list(
    @CurrentUser() user: AuthenticatedUser,
    @Param('environmentId') environmentId: string,
  ): Promise<PublishHistoryRow[]> {
    return this.service.listByEnvironment(user.id, environmentId);
  }
}

@Module({
  controllers: [PublishHistoryController],
  providers: [PublishHistoryService],
  exports: [PublishHistoryService],
})
export class PublishHistoryModule {}
