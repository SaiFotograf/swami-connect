import { Module } from '@nestjs/common';
import { SafeZonesController } from './safe-zones.controller';

@Module({
  controllers: [SafeZonesController],
})
export class SafeZonesModule {}