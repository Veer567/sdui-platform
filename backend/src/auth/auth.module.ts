import { Global, Module } from '@nestjs/common';
import { AuthService } from './auth.service.js';
import { SessionGuard } from './project-auth.guard.js';

@Global()
@Module({
  providers: [AuthService, SessionGuard],
  exports: [AuthService, SessionGuard],
})
export class AuthModule {}
