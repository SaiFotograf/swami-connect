import { Module } from '@nestjs/common';
import { PrismaModule } from '../prisma/prisma.module';
import { BhaktiController } from './bhakti.controller';
import { BhaktiService } from './bhakti.service';

@Module({
  imports: [PrismaModule],
  controllers: [BhaktiController],
  providers: [BhaktiService],
  exports: [BhaktiService],
})
export class BhaktiModule {}