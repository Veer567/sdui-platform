import type { INestApplication } from '@nestjs/common';
import { toNodeHandler } from 'better-auth/node';
import express, { type Express } from 'express';
import { AuthService } from './auth/auth.service.js';

export function configureApp(app: INestApplication): void {
  const expressApp = app.getHttpAdapter().getInstance() as Express;
  const authService = app.get(AuthService);

  // Mount Better Auth before body-parsing middleware so it can read raw request streams.
  const authHandler = toNodeHandler(authService.auth);
  expressApp.all('/api/auth/*splat', (req, res) => authHandler(req, res));

  // Request size limits (B-10); contract validator enforces 256 KB screen payload limit (C-7).
  const bodyLimit = process.env.REQUEST_SIZE_LIMIT ?? '512kb';
  expressApp.use(express.json({ limit: bodyLimit }));
  expressApp.use(express.urlencoded({ extended: true, limit: bodyLimit }));
}
