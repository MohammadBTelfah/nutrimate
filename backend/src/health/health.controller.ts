import { Controller, Get, HttpCode, ServiceUnavailableException } from '@nestjs/common';
import { InjectConnection } from '@nestjs/mongoose';
import { ConnectionStates, type Connection } from 'mongoose';
import { Public } from '../auth/auth.guard.js';

/** Public liveness/readiness probe. Exposes no user or config data. */
@Public()
@Controller('health')
export class HealthController {
  constructor(@InjectConnection() private readonly connection: Connection) {}

  @Get()
  @HttpCode(200)
  check() {
    const dbUp = this.connection.readyState === ConnectionStates.connected;
    if (!dbUp) {
      throw new ServiceUnavailableException({ status: 'error', database: 'down' });
    }
    return { status: 'ok', database: 'up' };
  }
}
