import { Body, Controller, Delete, ForbiddenException, Get, Headers, Param, Patch, Post, Query } from '@nestjs/common';
import { ChatGroupType, ChatMessageType, UserRole } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import { SwamiGateway } from '../realtime/swami.gateway';

@Controller('chat')
export class ChatController {
  constructor(
    private readonly prisma: PrismaService,
    private readonly gateway: SwamiGateway,
  ) {}

  @Get('groups')
  async listGroups(@Headers('x-user-id') userId?: string) {
    if (!userId) {
      return this.prisma.chatGroup.findMany({
        include: {
          _count: { select: { members: true } },
          messages: { orderBy: { createdAt: 'desc' }, take: 1, include: { sender: true } },
        },
        orderBy: { updatedAt: 'desc' },
      });
    }

    const user = await this.prisma.user.findUnique({ where: { id: userId } });
    if (user?.role === UserRole.ADMIN) {
      return this.prisma.chatGroup.findMany({
        include: {
          _count: { select: { members: true } },
          messages: { orderBy: { createdAt: 'desc' }, take: 1, include: { sender: true } },
        },
        orderBy: { updatedAt: 'desc' },
      });
    }

    return this.prisma.chatGroup.findMany({
      where: {
        OR: [
          { type: ChatGroupType.ALL_SWAMIS },
          { members: { some: { userId } } },
        ],
      },
      include: {
        _count: { select: { members: true } },
        messages: { orderBy: { createdAt: 'desc' }, take: 1, include: { sender: true } },
      },
      orderBy: { updatedAt: 'desc' },
    });
  }

  @Post('groups')
  async createCustomGroup(
    @Body() body: { name: string; guruId?: string; memberUserIds?: string[] },
  ) {
    const group = await this.prisma.chatGroup.create({
      data: {
        name: body.name.trim(),
        type: ChatGroupType.CUSTOM,
        guruId: body.guruId || null,
      },
    });
    for (const uid of body.memberUserIds || []) {
      await this.prisma.chatMember.upsert({
        where: { groupId_userId: { groupId: group.id, userId: uid } },
        update: {},
        create: { groupId: group.id, userId: uid, role: UserRole.SWAMI },
      });
    }
    return group;
  }

  @Patch('groups/:groupId/settings')
  updateGroupSettings(
    @Param('groupId') groupId: string,
    @Body() body: { adminOnlyMode?: boolean; pinnedMessageId?: string | null },
  ) {
    return this.prisma.chatGroup.update({
      where: { id: groupId },
      data: {
        ...(body.adminOnlyMode !== undefined ? { adminOnlyMode: body.adminOnlyMode } : {}),
        ...(body.pinnedMessageId !== undefined ? { pinnedMessageId: body.pinnedMessageId } : {}),
      },
    });
  }

  @Get('groups/:groupId/messages')
  listMessages(@Param('groupId') groupId: string, @Query('take') take?: string) {
    return this.prisma.chatMessage.findMany({
      where: { groupId },
      include: {
        sender: { select: { id: true, fullName: true, mobile: true, photoUrl: true, role: true } },
        liveShare: true,
        replyTo: {
          include: { sender: { select: { id: true, fullName: true } } },
        },
      },
      orderBy: { createdAt: 'asc' },
      take: Math.min(Number(take) || 100, 200),
    });
  }

  @Post('groups/:groupId/messages')
  async sendMessage(
    @Param('groupId') groupId: string,
    @Body()
    body: {
      senderId: string;
      msgType?: ChatMessageType;
      content?: string;
      mediaUrl?: string;
      latitude?: number;
      longitude?: number;
      placeLabel?: string;
      replyToId?: string;
      liveDurationMins?: number;
    },
  ) {
    const grp = await this.prisma.chatGroup.findUnique({ where: { id: groupId } });
    const senderUser = await this.prisma.user.findUnique({ where: { id: body.senderId } });
    if (grp?.adminOnlyMode && senderUser?.role === UserRole.SWAMI) {
      throw new ForbiddenException('Only Admin & Guru can send messages in this group');
    }
    const msgType = body.msgType ?? ChatMessageType.TEXT;
    const message = await this.prisma.chatMessage.create({
      data: {
        groupId,
        senderId: body.senderId,
        msgType,
        content: body.content ?? null,
        mediaUrl: body.mediaUrl ?? null,
        latitude: body.latitude ?? null,
        longitude: body.longitude ?? null,
        placeLabel: body.placeLabel ?? null,
        replyToId: body.replyToId || null,
      },
      include: {
        sender: { select: { id: true, fullName: true, mobile: true, photoUrl: true, role: true } },
        replyTo: { include: { sender: { select: { id: true, fullName: true } } } },
      },
    });

    let liveShare: unknown = null;
    if (
      msgType === ChatMessageType.LIVE_LOCATION &&
      body.latitude !== undefined &&
      body.longitude !== undefined
    ) {
      const durationMins = body.liveDurationMins ?? 60;
      liveShare = await this.prisma.liveLocationShare.create({
        data: {
          messageId: message.id,
          groupId,
          userId: body.senderId,
          latitude: body.latitude,
          longitude: body.longitude,
          expiresAt: new Date(Date.now() + durationMins * 60 * 1000),
          isActive: true,
        },
      });
    }

    await this.prisma.chatGroup.update({
      where: { id: groupId },
      data: { updatedAt: new Date() },
    });

    const fullMsg = { ...message, liveShare, groupName: grp?.name ?? 'Swami Group' };
    this.gateway.emitChatMessage(groupId, fullMsg as unknown as Record<string, unknown>);
    return fullMsg;
  }

  @Get('groups/:groupId/live-locations')
  getActiveLiveLocations(@Param('groupId') groupId: string) {
    return this.prisma.liveLocationShare.findMany({
      where: {
        groupId,
        isActive: true,
        expiresAt: { gt: new Date() },
      },
      include: {
        user: { select: { id: true, fullName: true, mobile: true, photoUrl: true } },
      },
    });
  }

  @Patch('live-locations/:shareId')
  async updateLiveLocation(
    @Param('shareId') shareId: string,
    @Body() body: { latitude: number; longitude: number },
  ) {
    const updated = await this.prisma.liveLocationShare.update({
      where: { id: shareId },
      data: { latitude: body.latitude, longitude: body.longitude },
      include: {
        user: { select: { id: true, fullName: true, mobile: true, photoUrl: true } },
      },
    });
    this.gateway.emitLiveLocation(updated.groupId, updated as unknown as Record<string, unknown>);
    return updated;
  }

  @Patch('live-locations/:shareId/stop')
  async stopLiveLocation(@Param('shareId') shareId: string) {
    const stopped = await this.prisma.liveLocationShare.update({
      where: { id: shareId },
      data: { isActive: false },
    });
    this.gateway.emitLiveLocation(stopped.groupId, {
      ...stopped,
      stopped: true,
    } as unknown as Record<string, unknown>);
    return stopped;
  }

  @Delete('messages/:messageId')
  async deleteMessage(@Param('messageId') messageId: string) {
    return this.prisma.chatMessage.update({
      where: { id: messageId },
      data: { isDeleted: true, content: 'This message was deleted', mediaUrl: null },
    });
  }
}