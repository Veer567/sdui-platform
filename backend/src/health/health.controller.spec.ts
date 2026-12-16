import { describe, expect, it } from 'vitest';
import type { DatabaseService } from '../db/database.service.js';
import { HealthController } from './health.controller.js';

describe('HealthController', () => {
  it('reports ok when database is up', async () => {
    const mockDb = { ping: async () => true } as unknown as DatabaseService;
    await expect(new HealthController(mockDb).check()).resolves.toEqual({
      status: 'ok',
      database: 'up',
    });
  });

  it('reports degraded when database is down', async () => {
    const mockDb = { ping: async () => false } as unknown as DatabaseService;
    await expect(new HealthController(mockDb).check()).resolves.toEqual({
      status: 'degraded',
      database: 'down',
    });
  });
});
