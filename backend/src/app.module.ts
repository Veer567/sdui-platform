import { Module } from '@nestjs/common';
import { ApplicationsModule } from './applications/applications.module.js';
import { AuthModule } from './auth/auth.module.js';
import { DatabaseModule } from './db/database.module.js';
import { DraftsModule } from './drafts/drafts.module.js';
import { EnvironmentsModule } from './environments/environments.module.js';
import { HealthModule } from './health/health.module.js';
import { PublishHistoryModule } from './publish-history/publish-history.module.js';
import { ReleasesModule } from './releases/releases.module.js';
import { ScreensModule } from './screens/screens.module.js';
import { SdkDeliveryModule } from './sdk-delivery/sdk-delivery.module.js';
import { SdkKeysModule } from './sdk-keys/sdk-keys.module.js';
import { TokensModule } from './tokens/tokens.module.js';

@Module({
  imports: [
    DatabaseModule,
    AuthModule,
    HealthModule,
    ApplicationsModule,
    EnvironmentsModule,
    SdkKeysModule,
    ScreensModule,
    DraftsModule,
    TokensModule,
    ReleasesModule,
    PublishHistoryModule,
    SdkDeliveryModule,
  ],
})
export class AppModule {}
