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

export interface EnvironmentSummary {
  id: string;
  organization_id: string;
  project_id: string;
  application_id: string;
  kind: 'development' | 'production';
  active_release_id: string | null;
}

@Injectable()
export class EnvironmentsService {
  constructor(
    private readonly db: DatabaseService,
    private readonly authService: AuthService,
  ) {}

  async listByApplication(userId: string, applicationId: string): Promise<EnvironmentSummary[]> {
    const appRes = await this.db.query<{ project_id: string }>(
      `SELECT project_id FROM applications WHERE id = $1`,
      [applicationId],
    );
    const app = appRes.rows[0];
    if (!app) {
      throw new NotFoundException('Application not found.');
    }
    await this.authService.requireProjectRole(userId, app.project_id, ['admin', 'editor']);

    const { rows } = await this.db.query<EnvironmentSummary>(
      `SELECT e.id, e.organization_id, e.project_id, e.application_id, e.kind,
              ep.release_id AS active_release_id
       FROM environments e
       LEFT JOIN environment_pointers ep ON ep.environment_id = e.id
       WHERE e.application_id = $1
       ORDER BY e.kind ASC`,
      [applicationId],
    );
    return rows;
  }
}

@Controller('v1/applications/:applicationId/environments')
@UseGuards(SessionGuard)
export class EnvironmentsController {
  constructor(private readonly service: EnvironmentsService) {}

  @Get()
  list(
    @CurrentUser() user: AuthenticatedUser,
    @Param('applicationId') applicationId: string,
  ): Promise<EnvironmentSummary[]> {
    return this.service.listByApplication(user.id, applicationId);
  }
}

@Module({
  controllers: [EnvironmentsController],
  providers: [EnvironmentsService],
  exports: [EnvironmentsService],
})
export class EnvironmentsModule {}
