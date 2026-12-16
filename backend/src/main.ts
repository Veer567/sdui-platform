import 'reflect-metadata';
import { existsSync } from 'node:fs';
import { NestFactory } from '@nestjs/core';
import { AppModule } from './app.module.js';
import { configureApp } from './app.setup.js';
import { AuthService } from './auth/auth.service.js';
import { DatabaseService } from './db/database.service.js';
import { seedDatabase } from './db/seed.js';

if (existsSync('.env')) {
  process.loadEnvFile('.env');
}

const app = await NestFactory.create(AppModule, { bodyParser: false });
configureApp(app);
app.enableShutdownHooks();

if (process.env.SEED_ON_BOOT !== 'false') {
  const db = app.get(DatabaseService);
  const authService = app.get(AuthService);
  await seedDatabase(db, authService);
}

await app.listen(Number(process.env.PORT ?? 3000), '0.0.0.0');
