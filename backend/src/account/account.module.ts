import { Controller, Delete, HttpCode, HttpStatus, Module } from '@nestjs/common';
import { MongooseModule } from '@nestjs/mongoose';
import { Throttle } from '@nestjs/throttler';
import { CurrentUser } from '../auth/auth.guard.js';
import type { AuthUser } from '../auth/supabase-jwt.verifier.js';
import { User, UserSchema } from '../users/user.schema.js';
import { UsersModule } from '../users/users.module.js';
import { AccountService } from './account.service.js';

@Controller('account')
export class AccountController {
  constructor(private readonly account: AccountService) {}

  /** Deletes the signed-in user's account and all of their data. Cannot be undone. */
  @Delete()
  @HttpCode(HttpStatus.NO_CONTENT)
  @Throttle({ default: { limit: 5, ttl: 60_000 } })
  remove(@CurrentUser() user: AuthUser) {
    return this.account.remove(user);
  }
}

@Module({
  imports: [MongooseModule.forFeature([{ name: User.name, schema: UserSchema }]), UsersModule],
  controllers: [AccountController],
  providers: [AccountService],
})
export class AccountModule {}
