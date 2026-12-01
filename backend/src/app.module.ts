import { Module } from '@nestjs/common';
import { ConfigModule } from '@nestjs/config';
import { AppController } from './app.controller';
import { AppService } from './app.service';
import { PrismaModule } from './prisma/prisma.module';
import { RealtimeModule } from './realtime/realtime.module';
import { AuthModule } from './auth/auth.module';
import { SwamisModule } from './swamis/swamis.module';
import { SafeZonesModule } from './safe-zones/safe-zones.module';
import { EventsModule } from './events/events.module';
import { ChatModule } from './chat/chat.module';
import { BhaktiModule } from './bhakti/bhakti.module';

@Module({
  imports: [
    ConfigModule.forRoot({ isGlobal: true }),
    PrismaModule,
    RealtimeModule,
    AuthModule,
    SwamisModule,
    SafeZonesModule,
    EventsModule,
    ChatModule,
    BhaktiModule,
  ],
  controllers: [AppController],
  providers: [AppService],
})
export class AppModule {}