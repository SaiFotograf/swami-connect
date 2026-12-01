import { Module } from '@nestjs/common';
import { SwamisController } from './swamis.controller';
import { SwamisService } from './swamis.service';

@Module({
  controllers: [SwamisController],
  providers: [SwamisService],
})
export class SwamisModule {}