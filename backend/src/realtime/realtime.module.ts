import { Module } from '@nestjs/common';
import { FcmPushService } from './fcm-push.service';
import { SwamiGateway } from './swami.gateway';

@Module({
  providers: [SwamiGateway, FcmPushService],
  exports: [SwamiGateway, FcmPushService],
})
export class RealtimeModule {}