import { readFileSync } from 'node:fs';
import { AuthService } from '../auth/auth.service.js';
import { DatabaseService } from '../db/database.service.js';

export interface SeedResult {
  organizationId: string;
  projectId: string;
  adminUserId: string;
  applicationId: string;
  devEnvironmentId: string;
  prodEnvironmentId: string;
  devSdkKey: string;
  tokenSetId: string;
}

export async function seedDatabase(
  db: DatabaseService,
  authService: AuthService,
): Promise<SeedResult> {
  const organizationId = 'org_default';
  const projectId = 'proj_default';
  const applicationId = 'app_campus_events';
  const devEnvironmentId = 'env_dev';
  const prodEnvironmentId = 'env_prod';
  const devSdkKey = 'pk_dev_campus_events';
  const tokenSetId = 'tok_default_v1';

  await db.query(
    `INSERT INTO organizations (id, name) VALUES ($1, $2) ON CONFLICT (id) DO NOTHING`,
    [organizationId, 'Pulse Default Organization'],
  );

  await db.query(
    `INSERT INTO projects (id, organization_id, name) VALUES ($1, $2, $3) ON CONFLICT (id) DO NOTHING`,
    [projectId, organizationId, 'Campus Events'],
  );

  const adminEmail = process.env.SEED_ADMIN_EMAIL ?? 'admin@pulse.local';
  const adminPassword = process.env.SEED_ADMIN_PASSWORD ?? 'pulse-admin-1234';

  const existingUser = await db.query<{ id: string }>(`SELECT id FROM "user" WHERE email = $1`, [
    adminEmail,
  ]);

  let adminUserId = existingUser.rows[0]?.id;
  if (!adminUserId) {
    const created = await authService.auth.api.signUpEmail({
      body: {
        name: 'Pulse Admin',
        email: adminEmail,
        password: adminPassword,
      },
    });
    adminUserId = created.user.id;
  }

  await db.query(
    `INSERT INTO project_members (id, organization_id, project_id, user_id, role)
     VALUES ($1, $2, $3, $4, 'admin')
     ON CONFLICT (project_id, user_id) DO NOTHING`,
    [`pm_${projectId}_${adminUserId}`, organizationId, projectId, adminUserId],
  );

  const lightTokensUrl = new URL('../../../contract/fixtures/tokens/light.json', import.meta.url);
  const lightTokens = JSON.parse(readFileSync(lightTokensUrl, 'utf8')) as Record<string, unknown>;

  await db.query(
    `INSERT INTO token_sets (id, organization_id, project_id, version, content)
     VALUES ($1, $2, $3, 1, $4::jsonb)
     ON CONFLICT (project_id, version) DO NOTHING`,
    [tokenSetId, organizationId, projectId, JSON.stringify(lightTokens)],
  );

  await db.query(
    `INSERT INTO applications (id, organization_id, project_id, name)
     VALUES ($1, $2, $3, $4)
     ON CONFLICT (id) DO NOTHING`,
    [applicationId, organizationId, projectId, 'Campus Events'],
  );

  await db.query(
    `INSERT INTO environments (id, organization_id, project_id, application_id, kind)
     VALUES ($1, $2, $3, $4, 'development'), ($5, $2, $3, $4, 'production')
     ON CONFLICT (application_id, kind) DO NOTHING`,
    [devEnvironmentId, organizationId, projectId, applicationId, prodEnvironmentId],
  );

  await db.query(
    `INSERT INTO sdk_keys (id, organization_id, project_id, environment_id, key, status)
     VALUES ($1, $2, $3, $4, $5, 'active')
     ON CONFLICT (key) DO NOTHING`,
    ['key_dev_default', organizationId, projectId, devEnvironmentId, devSdkKey],
  );

  return {
    organizationId,
    projectId,
    adminUserId,
    applicationId,
    devEnvironmentId,
    prodEnvironmentId,
    devSdkKey,
    tokenSetId,
  };
}
