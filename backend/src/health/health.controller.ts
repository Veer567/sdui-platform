import { Controller, Get } from '@nestjs/common';
import { DatabaseService } from '../db/database.service.js';

export interface HealthStatus {
  status: 'ok' | 'degraded';
  database: 'up' | 'down';
}

/**
 * Liveness & readiness check for Docker Compose and hosting providers.
 */
@Controller('health')
export class HealthController {
  constructor(private readonly db: DatabaseService) {}

  @Get()
  async check(): Promise<HealthStatus> {
    const dbUp = await this.db.ping();
    return {
      status: dbUp ? 'ok' : 'degraded',
      database: dbUp ? 'up' : 'down',
    };
  }
}
