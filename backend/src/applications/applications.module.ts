import { randomUUID } from 'node:crypto';
import {
  BadRequestException,
  Controller,
  Get,
  Injectable,
  Module,
  Post,
  Query,
  Body,
  UseGuards,
} from '@nestjs/common';
import { AuthService, type AuthenticatedUser } from '../auth/auth.service.js';
import { CurrentUser, SessionGuard } from '../auth/project-auth.guard.js';
import { DatabaseService } from '../db/database.service.js';

export interface ApplicationRow {
  id: string;
  organization_id: string;
  project_id: string;
  name: string;
  created_at: string;
}

@Injectable()
export class ApplicationsService {
  constructor(
    private readonly db: DatabaseService,
    private readonly authService: AuthService,
  ) {}

  async list(userId: string, projectId?: string): Promise<ApplicationRow[]> {
    if (projectId) {
      await this.authService.requireProjectRole(userId, projectId, ['admin', 'editor']);
      const { rows } = await this.db.query<ApplicationRow>(
        `SELECT id, organization_id, project_id, name, created_at
         FROM applications
         WHERE project_id = $1
         ORDER BY created_at ASC`,
        [projectId],
      );
      return rows;
    }

    const { rows } = await this.db.query<ApplicationRow>(
      `SELECT a.id, a.organization_id, a.project_id, a.name, a.created_at
       FROM applications a
       INNER JOIN project_members pm ON pm.project_id = a.project_id
       WHERE pm.user_id = $1
       ORDER BY a.created_at ASC`,
      [userId],
    );
    return rows;
  }

  async create(userId: string, projectId: string, name: string): Promise<ApplicationRow> {
    if (!projectId || !name || !name.trim()) {
      throw new BadRequestException('projectId and name are required.');
    }
    const membership = await this.authService.requireProjectRole(userId, projectId, [
      'admin',
      'editor',
    ]);
    const appId = `app_${randomUUID()}`;
    const devId = `env_${randomUUID()}`;
    const prodId = `env_${randomUUID()}`;

    return this.db.transaction(async (client) => {
      const { rows } = await client.query<ApplicationRow>(
        `INSERT INTO applications (id, organization_id, project_id, name)
         VALUES ($1, $2, $3, $4)
         RETURNING id, organization_id, project_id, name, created_at`,
        [appId, membership.organizationId, membership.projectId, name.trim()],
      );
      await client.query(
        `INSERT INTO environments (id, organization_id, project_id, application_id, kind)
         VALUES ($1, $2, $3, $4, 'development'), ($5, $2, $3, $4, 'production')`,
        [devId, membership.organizationId, membership.projectId, appId, prodId],
      );
      return rows[0]!;
    });
  }
}

@Controller('v1/applications')
@UseGuards(SessionGuard)
export class ApplicationsController {
  constructor(private readonly service: ApplicationsService) {}

  @Get()
  list(
    @CurrentUser() user: AuthenticatedUser,
    @Query('projectId') projectId?: string,
  ): Promise<ApplicationRow[]> {
    return this.service.list(user.id, projectId);
  }

  @Post()
  create(
    @CurrentUser() user: AuthenticatedUser,
    @Body() body: { projectId?: string; name?: string },
  ): Promise<ApplicationRow> {
    return this.service.create(user.id, body.projectId ?? '', body.name ?? '');
  }
}

@Module({
  controllers: [ApplicationsController],
  providers: [ApplicationsService],
  exports: [ApplicationsService],
})
export class ApplicationsModule {}
