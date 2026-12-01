import { Global, Module } from '@nestjs/common';
import { SwamiGateway } from './swami.gateway';

@Global()
@Module({
  providers: [SwamiGateway],
  exports: [SwamiGateway],
})
export class RealtimeModule {}