import { Logger } from '@nestjs/common';
import {
  ConnectedSocket,
  MessageBody,
  OnGatewayConnection,
  OnGatewayDisconnect,
  SubscribeMessage,
  WebSocketGateway,
  WebSocketServer,
} from '@nestjs/websockets';
import { Server, Socket } from 'socket.io';

@WebSocketGateway({
  cors: { origin: '*', credentials: true },
  pingInterval: 20000,
  pingTimeout: 25000,
})
export class SwamiGateway implements OnGatewayConnection, OnGatewayDisconnect {
  private readonly logger = new Logger(SwamiGateway.name);

  @WebSocketServer()
  server!: Server;

  handleConnection(client: Socket): void {
    this.logger.debug(`Socket connected: ${client.id}`);
  }

  handleDisconnect(client: Socket): void {
    this.logger.debug(`Socket disconnected: ${client.id}`);
  }

  @SubscribeMessage('join:admin')
  async handleJoinAdmin(@ConnectedSocket() client: Socket) {
    await client.join('admin:all');
    return { ok: true };
  }

  @SubscribeMessage('join:guru')
  async handleJoinGuru(
    @ConnectedSocket() client: Socket,
    @MessageBody() body: { guruId?: string },
  ) {
    if (body?.guruId) {
      await client.join(`guru:${body.guruId}`);
    }
    return { ok: true };
  }

  @SubscribeMessage('join:swami')
  async handleJoinSwami(
    @ConnectedSocket() client: Socket,
    @MessageBody() body: { swamiId?: string; userId?: string },
  ) {
    if (body?.swamiId) await client.join(`swami:${body.swamiId}`);
    if (body?.userId) await client.join(`user:${body.userId}`);
    return { ok: true };
  }

  @SubscribeMessage('join:group')
  async handleJoinGroup(
    @ConnectedSocket() client: Socket,
    @MessageBody() body: { groupId?: string },
  ) {
    if (body?.groupId) {
      await client.join(`group:${body.groupId}`);
    }
    return { ok: true };
  }

  emitTelemetry(guruId: string | null | undefined, payload: Record<string, unknown>) {
    this.server?.to('admin:all').emit('swami:telemetry', payload);
    if (guruId) {
      this.server?.to(`guru:${guruId}`).emit('swami:telemetry', payload);
    }
  }

  emitSecurityAlert(guruId: string | null | undefined, payload: Record<string, unknown>) {
    if (guruId) {
      this.server.to(`guru:${guruId}`).emit('security:alert', payload);
    }
    this.server.to('admins').emit('security:alert', payload);
    this.server.emit('security:alert', payload);
  }

  emitRemoteSiren(swamiId: string, payload: Record<string, unknown>) {
    this.server?.to(`swami:${swamiId}`).emit('theft:siren', payload);
  }

  emitEventReminder(guruId: string | null | undefined, payload: Record<string, unknown>) {
    if (guruId) {
      this.server?.to(`guru:${guruId}`).emit('event:reminder', payload);
      this.server?.to('admin:all').emit('event:reminder', payload);
    } else {
      this.server?.emit('event:reminder', payload);
    }
  }

  emitChatMessage(groupId: string, payload: Record<string, unknown>) {
    this.server?.to(`group:${groupId}`).emit('chat:message', payload);
  }

  emitLiveLocation(groupId: string, payload: Record<string, unknown>) {
    this.server?.to(`group:${groupId}`).emit('chat:live_location:update', payload);
  }
}