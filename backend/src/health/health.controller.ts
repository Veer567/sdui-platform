import { Controller, Get } from '@nestjs/common';

export interface HealthStatus {
  status: 'ok';
}

/**
 * Liveness check used by Docker Compose and, later, the hosting provider.
 * A readiness check that includes PostgreSQL arrives with the database module in Phase 3.
 */
@Controller('health')
export class HealthController {
  @Get()
  check(): HealthStatus {
    return { status: 'ok' };
  }
}
