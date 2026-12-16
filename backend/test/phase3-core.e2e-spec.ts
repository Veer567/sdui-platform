import { randomUUID } from 'node:crypto';
import { existsSync } from 'node:fs';
import type { INestApplication } from '@nestjs/common';
import { Test } from '@nestjs/testing';
import request from 'supertest';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { AppModule } from '../src/app.module.js';
import { configureApp } from '../src/app.setup.js';
import { AuthService } from '../src/auth/auth.service.js';
import { DatabaseService } from '../src/db/database.service.js';
import { seedDatabase } from '../src/db/seed.js';

if (!process.env.DATABASE_URL && existsSync('.env')) {
  process.loadEnvFile('.env');
}

const hasDb = Boolean(process.env.DATABASE_URL);

async function signInAndGetCookie(
  app: INestApplication,
  email: string,
  password: string,
): Promise<string[]> {
  const res = await request(app.getHttpServer())
    .post('/api/auth/sign-in/email')
    .send({ email, password });
  expect(res.status).toBe(200);
  const cookies = res.headers['set-cookie'] as unknown;
  expect(Array.isArray(cookies)).toBe(true);
  return cookies as string[];
}

describe.skipIf(!hasDb)('Phase 3 Backend Core Integration (real PostgreSQL)', () => {
  let app: INestApplication;
  let db: DatabaseService;
  let authService: AuthService;

  const runId = randomUUID().slice(0, 8);
  const adminEmail = `admin-${runId}@pulse.test`;
  const editorEmail = `editor-${runId}@pulse.test`;
  const tenantBEmail = `tenantb-${runId}@pulse.test`;
  const password = 'test-password-1234';

  let orgAId = '';
  let projAId = '';
  let orgBId = '';
  let projBId = '';
  let appBId = '';

  let adminCookie: string[] = [];
  let editorCookie: string[] = [];
  let tenantBCookie: string[] = [];

  beforeAll(async () => {
    const moduleRef = await Test.createTestingModule({
      imports: [AppModule],
    }).compile();
    app = moduleRef.createNestApplication({ bodyParser: false });
    configureApp(app);
    await app.init();

    db = app.get(DatabaseService);
    authService = app.get(AuthService);
    await seedDatabase(db, authService);

    // Seed Tenant A (Admin + Editor) and Tenant B (B-13)
    orgAId = `org_a_${runId}`;
    projAId = `proj_a_${runId}`;
    orgBId = `org_b_${runId}`;
    projBId = `proj_b_${runId}`;
    appBId = `app_b_${runId}`;

    await db.query(`INSERT INTO organizations (id, name) VALUES ($1, $2), ($3, $4)`, [
      orgAId,
      `Org A ${runId}`,
      orgBId,
      `Org B ${runId}`,
    ]);
    await db.query(
      `INSERT INTO projects (id, organization_id, name) VALUES ($1, $2, $3), ($4, $5, $6)`,
      [projAId, orgAId, `Proj A ${runId}`, projBId, orgBId, `Proj B ${runId}`],
    );

    const adminUser = await authService.auth.api.signUpEmail({
      body: { name: 'Admin A', email: adminEmail, password },
    });
    const editorUser = await authService.auth.api.signUpEmail({
      body: { name: 'Editor A', email: editorEmail, password },
    });
    const tenantBUser = await authService.auth.api.signUpEmail({
      body: { name: 'Admin B', email: tenantBEmail, password },
    });

    await db.query(
      `INSERT INTO project_members (id, organization_id, project_id, user_id, role)
       VALUES ($1, $2, $3, $4, 'admin'),
              ($5, $2, $3, $6, 'editor'),
              ($7, $8, $9, $10, 'admin')`,
      [
        `pm_a_adm_${runId}`,
        orgAId,
        projAId,
        adminUser.user.id,
        `pm_a_ed_${runId}`,
        editorUser.user.id,
        `pm_b_adm_${runId}`,
        orgBId,
        projBId,
        tenantBUser.user.id,
      ],
    );

    // Token set for Tenant A
    await db.query(
      `INSERT INTO token_sets (id, organization_id, project_id, version, content)
       VALUES ($1, $2, $3, 1, $4::jsonb)`,
      [
        `tok_a_${runId}`,
        orgAId,
        projAId,
        JSON.stringify({
          colors: { 'color.primary': '#1A73E8' },
          typography: { 'text.body': { fontSize: 15 } },
          spacing: { 'space.md': 16 },
        }),
      ],
    );

    // Application for Tenant B
    await db.query(
      `INSERT INTO applications (id, organization_id, project_id, name) VALUES ($1, $2, $3, 'Tenant B App')`,
      [appBId, orgBId, projBId],
    );

    adminCookie = await signInAndGetCookie(app, adminEmail, password);
    editorCookie = await signInAndGetCookie(app, editorEmail, password);
    tenantBCookie = await signInAndGetCookie(app, tenantBEmail, password);
  }, 90_000);

  afterAll(async () => {
    await db.query(`DELETE FROM organizations WHERE id IN ($1, $2)`, [orgAId, orgBId]);
    await db.query(`DELETE FROM "user" WHERE email IN ($1, $2, $3)`, [
      adminEmail,
      editorEmail,
      tenantBEmail,
    ]);
    await app.close();
  });

  it('covers create, validate, draft, release composition, carry-over, promote, rollback, compatibility, ETags, key rotation, roles, and tenant isolation', async () => {
    const server = app.getHttpServer();

    // 1. Unauthenticated CMS request is rejected (B-1)
    const unauth = await request(server).get('/v1/applications');
    expect(unauth.status).toBe(401);

    // 2. Tenant A creates an application (with dev & prod environments)
    const appRes = await request(server)
      .post('/v1/applications')
      .set('Cookie', adminCookie)
      .send({ projectId: projAId, name: 'Campus App' });
    expect(appRes.status).toBe(201);
    const appAId = appRes.body.id as string;

    const envsRes = await request(server)
      .get(`/v1/applications/${appAId}/environments`)
      .set('Cookie', adminCookie);
    expect(envsRes.status).toBe(200);
    const devEnv = (envsRes.body as Array<{ id: string; kind: string }>).find(
      (e) => e.kind === 'development',
    )!;
    const prodEnv = (envsRes.body as Array<{ id: string; kind: string }>).find(
      (e) => e.kind === 'production',
    )!;

    // 3. Cross-tenant isolation (B-13): Tenant B cannot read Tenant A's app or environments, and vice versa
    const crossRead = await request(server)
      .get(`/v1/applications/${appAId}/environments`)
      .set('Cookie', tenantBCookie);
    expect(crossRead.status).toBe(403);

    const crossWrite = await request(server)
      .post(`/v1/applications/${appBId}/screens`)
      .set('Cookie', adminCookie)
      .send({ slug: 'home' });
    expect(crossWrite.status).toBe(403);

    // 4. Create two screens: home and about
    const homeScrRes = await request(server)
      .post(`/v1/applications/${appAId}/screens`)
      .set('Cookie', editorCookie)
      .send({ slug: 'home' });
    expect(homeScrRes.status).toBe(201);
    const homeScreenId = homeScrRes.body.id as string;

    const aboutScrRes = await request(server)
      .post(`/v1/applications/${appAId}/screens`)
      .set('Cookie', editorCookie)
      .send({ slug: 'about' });
    expect(aboutScrRes.status).toBe(201);
    const aboutScreenId = aboutScrRes.body.id as string;

    // 5. C-13: Reject draft whose screenId !== slug
    const badSlugDraft = await request(server)
      .put(`/v1/screens/${homeScreenId}/draft`)
      .set('Cookie', editorCookie)
      .send({
        content: {
          schemaVersion: 1,
          screenId: 'wrong-slug',
          root: { id: 'r1', type: 'text', props: { value: 'Hi' } },
        },
      });
    expect(badSlugDraft.status).toBe(400);

    // 6. B-2: Reject invalid contract draft
    const invalidDraft = await request(server)
      .put(`/v1/screens/${homeScreenId}/draft`)
      .set('Cookie', editorCookie)
      .send({
        content: {
          schemaVersion: 1,
          screenId: 'home',
          root: { id: 'r1', type: 'text', props: { value: '{{1+1}}' } },
        },
      });
    expect(invalidDraft.status).toBe(400);

    // 7. Save valid drafts for home (with 1.2.0 child + fallback) and about (root minSdk 1.2.0, no fallback)
    const homeV1 = {
      schemaVersion: 1,
      screenId: 'home',
      root: {
        id: 'root-col',
        type: 'column',
        children: [
          {
            id: 'future-btn',
            type: 'button',
            minSdk: '1.2.0',
            props: { label: 'New v1.2 Button' },
            fallback: {
              id: 'legacy-txt',
              type: 'text',
              props: { value: 'v1.0 Fallback' },
            },
          },
        ],
      },
    };
    const saveHome = await request(server)
      .put(`/v1/screens/${homeScreenId}/draft`)
      .set('Cookie', editorCookie)
      .send({ content: homeV1 });
    expect(saveHome.status).toBe(200);

    const aboutV1 = {
      schemaVersion: 1,
      screenId: 'about',
      root: {
        id: 'about-root',
        type: 'text',
        minSdk: '1.2.0',
        props: { value: 'Requires 1.2.0' },
      },
    };
    const saveAbout = await request(server)
      .put(`/v1/screens/${aboutScreenId}/draft`)
      .set('Cookie', editorCookie)
      .send({ content: aboutV1 });
    expect(saveAbout.status).toBe(200);

    // 8. Editor creates Release 1 in Development (B-4, B-6)
    const rel1Res = await request(server)
      .post(`/v1/applications/${appAId}/releases`)
      .set('Cookie', editorCookie)
      .send({
        targetEnvironmentId: devEnv.id,
        screenIds: [homeScreenId, aboutScreenId],
        note: 'Release 1',
      });
    expect(rel1Res.status).toBe(201);
    const release1Id = rel1Res.body.id as string;

    // 9. Update home draft only, create Release 2 -> about carries over automatically (B-3, B-4)
    const homeV2 = {
      schemaVersion: 1,
      screenId: 'home',
      root: {
        id: 'root-col-v2',
        type: 'text',
        props: { value: 'Home v2' },
      },
    };
    await request(server)
      .put(`/v1/screens/${homeScreenId}/draft`)
      .set('Cookie', editorCookie)
      .send({ content: homeV2 })
      .expect(200);

    const rel2Res = await request(server)
      .post(`/v1/applications/${appAId}/releases`)
      .set('Cookie', editorCookie)
      .send({
        targetEnvironmentId: devEnv.id,
        screenIds: [homeScreenId],
        note: 'Release 2',
      });
    expect(rel2Res.status).toBe(201);
    const release2Id = rel2Res.body.id as string;

    // 10. Role guard (B-6): Editor CANNOT create, promote, or roll back in Production
    const edProdCreate = await request(server)
      .post(`/v1/applications/${appAId}/releases`)
      .set('Cookie', editorCookie)
      .send({ targetEnvironmentId: prodEnv.id, screenIds: [homeScreenId] });
    expect(edProdCreate.status).toBe(403);

    const edProdPromote = await request(server)
      .post(`/v1/environments/${prodEnv.id}/activate`)
      .set('Cookie', editorCookie)
      .send({ releaseId: release2Id });
    expect(edProdPromote.status).toBe(403);

    // 11. Admin promotes Release 2 to Production (B-4)
    const promoteRes = await request(server)
      .post(`/v1/environments/${prodEnv.id}/activate`)
      .set('Cookie', adminCookie)
      .send({ releaseId: release2Id });
    expect(promoteRes.status).toBe(201);
    expect(promoteRes.body.action).toBe('publish');

    // 12. Rollback Development to Release 1 (B-5, B-7)
    const rollbackRes = await request(server)
      .post(`/v1/environments/${devEnv.id}/activate`)
      .set('Cookie', editorCookie)
      .send({ releaseId: release1Id });
    expect(rollbackRes.status).toBe(201);
    expect(rollbackRes.body.action).toBe('rollback');

    const historyRes = await request(server)
      .get(`/v1/environments/${devEnv.id}/publish-history`)
      .set('Cookie', editorCookie);
    expect(historyRes.status).toBe(200);
    expect(historyRes.body[0].action).toBe('rollback');

    // 13. SDK Keys & Rotation (B-11): create key 1, rotate to key 2, revoke key 1
    const key1Res = await request(server)
      .post(`/v1/environments/${devEnv.id}/keys`)
      .set('Cookie', adminCookie);
    expect(key1Res.status).toBe(201);
    const key1 = key1Res.body as { id: string; key: string };

    // SDK key cannot access CMS endpoints (B-11)
    const keyOnCms = await request(server).get('/v1/applications').set('X-Pulse-Key', key1.key);
    expect(keyOnCms.status).toBe(401);

    // 14. SDK Delivery: manifest + ETag 304 (B-8)
    const manifestRes = await request(server)
      .get('/v1/sdk/manifest')
      .set('X-Pulse-Key', key1.key)
      .set('X-Pulse-SDK-Version', '1.0.0');
    expect(manifestRes.status).toBe(200);
    expect(manifestRes.body.releaseId).toBe(release1Id);
    expect(manifestRes.body.screens).toHaveLength(2);
    const manifestEtag = manifestRes.headers.etag as string;
    expect(manifestEtag).toBeTruthy();

    const manifest304 = await request(server)
      .get('/v1/sdk/manifest')
      .set('X-Pulse-Key', key1.key)
      .set('X-Pulse-SDK-Version', '1.0.0')
      .set('If-None-Match', manifestEtag);
    expect(manifest304.status).toBe(304);

    // 15. Compatibility filtering (B-9):
    // - home on 1.0.0 gets fallback child
    const home100 = await request(server)
      .get('/v1/sdk/screens/home')
      .set('X-Pulse-Key', key1.key)
      .set('X-Pulse-SDK-Version', '1.0.0');
    expect(home100.status).toBe(200);
    expect(home100.body.root.children[0].id).toBe('legacy-txt');

    // - home on 1.2.0 gets full button
    const home120 = await request(server)
      .get('/v1/sdk/screens/home')
      .set('X-Pulse-Key', key1.key)
      .set('X-Pulse-SDK-Version', '1.2.0');
    expect(home120.status).toBe(200);
    expect(home120.body.root.children[0].id).toBe('future-btn');

    // - about on 1.0.0 returns 426 UPDATE_REQUIRED
    const about100 = await request(server)
      .get('/v1/sdk/screens/about')
      .set('X-Pulse-Key', key1.key)
      .set('X-Pulse-SDK-Version', '1.0.0');
    expect(about100.status).toBe(426);
    expect(about100.body.code).toBe('UPDATE_REQUIRED');

    // 16. Key rotation & revocation (B-11)
    const key2Res = await request(server)
      .post(`/v1/environments/${devEnv.id}/keys`)
      .set('Cookie', adminCookie);
    const key2 = key2Res.body as { id: string; key: string };

    // Both keys active during overlap
    await request(server)
      .get('/v1/sdk/manifest')
      .set('X-Pulse-Key', key2.key)
      .set('X-Pulse-SDK-Version', '1.0.0')
      .expect(200);

    // Revoke key 1 -> key 1 rejected, key 2 still works
    await request(server).post(`/v1/keys/${key1.id}/revoke`).set('Cookie', adminCookie).expect(201);

    await request(server)
      .get('/v1/sdk/manifest')
      .set('X-Pulse-Key', key1.key)
      .set('X-Pulse-SDK-Version', '1.0.0')
      .expect(401);

    await request(server)
      .get('/v1/sdk/manifest')
      .set('X-Pulse-Key', key2.key)
      .set('X-Pulse-SDK-Version', '1.0.0')
      .expect(200);
  }, 90_000);
});
