import { createHash } from 'node:crypto';
import {
  BadRequestException,
  Controller,
  Get,
  Headers,
  HttpException,
  HttpStatus,
  Injectable,
  Module,
  NotFoundException,
  Param,
  Req,
  Res,
  UnauthorizedException,
} from '@nestjs/common';
import type { Screen } from '@pulse/contract';
import type { Request, Response } from 'express';
import { DatabaseService } from '../db/database.service.js';
import { filterScreenForSdk } from './compatibility.js';

const SEMVER_RE = /^\d+\.\d+\.\d+$/;

interface RateBucket {
  count: number;
  resetAt: number;
}

@Injectable()
export class SdkDeliveryService {
  private readonly buckets = new Map<string, RateBucket>();

  constructor(private readonly db: DatabaseService) {}

  async authenticateAndRateLimit(
    sdkKey: string | undefined,
    sdkVersion: string | undefined,
  ): Promise<{ environmentId: string; keyId: string; sdkVersion: string }> {
    if (!sdkKey) {
      throw new UnauthorizedException('Missing X-Pulse-Key header.');
    }
    if (!sdkVersion || !SEMVER_RE.test(sdkVersion)) {
      throw new BadRequestException(
        'Missing or invalid X-Pulse-SDK-Version header (expected semver, e.g. 1.0.0).',
      );
    }

    const { rows } = await this.db.query<{
      id: string;
      environment_id: string;
      status: 'active' | 'revoked';
    }>(`SELECT id, environment_id, status FROM sdk_keys WHERE key = $1`, [sdkKey]);

    const keyRow = rows[0];
    if (!keyRow || keyRow.status !== 'active') {
      throw new UnauthorizedException('Invalid or revoked SDK key.');
    }

    this.enforceRateLimit(keyRow.id);

    // Best-effort last_used_at update
    await this.db.query(`UPDATE sdk_keys SET last_used_at = now() WHERE id = $1`, [keyRow.id]);

    return {
      environmentId: keyRow.environment_id,
      keyId: keyRow.id,
      sdkVersion,
    };
  }

  private enforceRateLimit(keyId: string): void {
    const maxRequests = Number(process.env.SDK_RATE_LIMIT_MAX ?? 120);
    const windowMs = Number(process.env.SDK_RATE_LIMIT_WINDOW_MS ?? 60_000);
    const now = Date.now();

    const bucket = this.buckets.get(keyId);
    if (!bucket || now >= bucket.resetAt) {
      this.buckets.set(keyId, { count: 1, resetAt: now + windowMs });
      return;
    }
    bucket.count += 1;
    if (bucket.count > maxRequests) {
      throw new HttpException(
        {
          statusCode: HttpStatus.TOO_MANY_REQUESTS,
          message: 'Rate limit exceeded for SDK key.',
        },
        HttpStatus.TOO_MANY_REQUESTS,
      );
    }
  }

  async getManifest(environmentId: string): Promise<{
    releaseId: string | null;
    tokenSetVersion: number | null;
    tokenSet: Record<string, unknown> | null;
    screens: Array<{ screenId: string; version: number; minSdk: string }>;
  }> {
    const ptrRes = await this.db.query<{ release_id: string }>(
      `SELECT release_id FROM environment_pointers WHERE environment_id = $1`,
      [environmentId],
    );
    const releaseId = ptrRes.rows[0]?.release_id;
    if (!releaseId) {
      return {
        releaseId: null,
        tokenSetVersion: null,
        tokenSet: null,
        screens: [],
      };
    }

    const tokRes = await this.db.query<{
      version: number;
      content: Record<string, unknown>;
    }>(
      `SELECT ts.version, ts.content
       FROM releases r
       INNER JOIN token_sets ts ON ts.id = r.token_set_id
       WHERE r.id = $1`,
      [releaseId],
    );
    const tok = tokRes.rows[0];

    const scrRes = await this.db.query<{
      slug: string;
      number: number;
      min_sdk: string;
    }>(
      `SELECT s.slug, sv.number, sv.min_sdk
       FROM release_screens rs
       INNER JOIN screen_versions sv ON sv.id = rs.screen_version_id
       INNER JOIN screens s ON s.id = sv.screen_id
       WHERE rs.release_id = $1
       ORDER BY s.slug ASC`,
      [releaseId],
    );

    return {
      releaseId,
      tokenSetVersion: tok?.version ?? null,
      tokenSet: tok?.content ?? null,
      screens: scrRes.rows.map((r) => ({
        screenId: r.slug,
        version: r.number,
        minSdk: r.min_sdk,
      })),
    };
  }

  async getScreen(
    environmentId: string,
    screenSlug: string,
    sdkVersion: string,
  ): Promise<{ releaseId: string; screen: Screen }> {
    const ptrRes = await this.db.query<{ release_id: string }>(
      `SELECT release_id FROM environment_pointers WHERE environment_id = $1`,
      [environmentId],
    );
    const releaseId = ptrRes.rows[0]?.release_id;
    if (!releaseId) {
      throw new NotFoundException('No active release in this environment.');
    }

    const scrRes = await this.db.query<{ content: Screen }>(
      `SELECT sv.content
       FROM release_screens rs
       INNER JOIN screen_versions sv ON sv.id = rs.screen_version_id
       INNER JOIN screens s ON s.id = sv.screen_id
       WHERE rs.release_id = $1 AND s.slug = $2`,
      [releaseId, screenSlug],
    );
    const row = scrRes.rows[0];
    if (!row) {
      throw new NotFoundException(`Screen "${screenSlug}" not found in active release.`);
    }

    const outcome = filterScreenForSdk(row.content, sdkVersion);
    if (outcome.status === 'update_required') {
      throw new HttpException(
        {
          code: 'UPDATE_REQUIRED',
          screenId: screenSlug,
          minSdk: outcome.minSdk,
          clientSdk: sdkVersion,
          message: `Screen "${screenSlug}" requires SDK >= ${outcome.minSdk}.`,
        },
        426,
      );
    }

    return { releaseId, screen: outcome.screen };
  }

  computeEtag(payload: unknown): string {
    const hash = createHash('sha256').update(JSON.stringify(payload)).digest('hex').slice(0, 32);
    return `"${hash}"`;
  }
}

@Controller('v1/sdk')
export class SdkDeliveryController {
  constructor(private readonly service: SdkDeliveryService) {}

  @Get('manifest')
  async manifest(
    @Headers('x-pulse-key') sdkKey: string | undefined,
    @Headers('x-pulse-sdk-version') sdkVersion: string | undefined,
    @Req() req: Request,
    @Res({ passthrough: true }) res: Response,
  ): Promise<unknown> {
    const auth = await this.service.authenticateAndRateLimit(sdkKey, sdkVersion);
    const manifest = await this.service.getManifest(auth.environmentId);
    const etag = this.service.computeEtag(manifest);
    res.setHeader('ETag', etag);

    if (req.headers['if-none-match'] === etag) {
      res.status(HttpStatus.NOT_MODIFIED);
      return;
    }
    return manifest;
  }

  @Get('screens/:screenId')
  async screen(
    @Headers('x-pulse-key') sdkKey: string | undefined,
    @Headers('x-pulse-sdk-version') sdkVersion: string | undefined,
    @Param('screenId') screenId: string,
    @Req() req: Request,
    @Res({ passthrough: true }) res: Response,
  ): Promise<unknown> {
    const auth = await this.service.authenticateAndRateLimit(sdkKey, sdkVersion);
    const result = await this.service.getScreen(auth.environmentId, screenId, auth.sdkVersion);
    const etag = this.service.computeEtag(result);
    res.setHeader('ETag', etag);

    if (req.headers['if-none-match'] === etag) {
      res.status(HttpStatus.NOT_MODIFIED);
      return;
    }
    return result.screen;
  }
}

@Module({
  controllers: [SdkDeliveryController],
  providers: [SdkDeliveryService],
  exports: [SdkDeliveryService],
})
export class SdkDeliveryModule {}
