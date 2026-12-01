import { BadRequestException, ForbiddenException, Injectable, NotFoundException } from '@nestjs/common';
import { ChatGroupType, ChatMessageType, GroupMemberRole, JoinRequestStatus, UserRole } from '@prisma/client';
import { randomBytes } from 'crypto';
import { PrismaService } from '../prisma/prisma.service';
import { SwamiGateway } from '../realtime/swami.gateway';

@Injectable()
export class ChatService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly gateway: SwamiGateway,
  ) {}

  private async getActor(userId?: string) {
    if (!userId) return null;
    return this.prisma.user.findUnique({ where: { id: userId } });
  }

  async requireMembership(groupId: string, userId?: string) {
    const group = await this.prisma.chatGroup.findUnique({ where: { id: groupId } });
    if (!group) throw new NotFoundException('Group not found');
    const user = await this.getActor(userId);
    if (!user) throw new ForbiddenException('Authentication required');

    const member = await this.prisma.chatMember.findUnique({
      where: { groupId_userId: { groupId, userId: user.id } },
    });

    if (!member && user.role !== UserRole.ADMIN && group.type !== ChatGroupType.ALL_SWAMIS) {
      throw new ForbiddenException('You are not a member of this group');
    }

    return { group, user, member };
  }

  async requirePrivilegedRole(groupId: string, userId?: string, allowModerator = true) {
    const { group, user, member } = await this.requireMembership(groupId, userId);
    if (user.role === UserRole.ADMIN || user.role === UserRole.GURU) {
      return { group, user, member };
    }
    const allowed: GroupMemberRole[] = allowModerator
      ? [GroupMemberRole.OWNER, GroupMemberRole.ADMIN, GroupMemberRole.MODERATOR]
      : [GroupMemberRole.OWNER, GroupMemberRole.ADMIN];
    if (!member || !allowed.includes(member.groupRole)) {
      throw new ForbiddenException('Insufficient group permissions');
    }
    return { group, user, member };
  }

  async logAudit(groupId: string, actorId: string, action: string, details?: string) {
    await this.prisma.chatAuditLog
      .create({
        data: { groupId, actorId, action, details: details ?? null },
      })
      .catch(() => {});
  }

  async listGroups(userId?: string) {
    if (!userId) {
      return this.prisma.chatGroup.findMany({
        include: {
          _count: { select: { members: true } },
          messages: { orderBy: { createdAt: 'desc' }, take: 1, include: { sender: true } },
        },
        orderBy: { updatedAt: 'desc' },
      });
    }

    const user = await this.getActor(userId);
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

  async createGroup(
    actorUserId: string | undefined,
    body: {
      name: string;
      description?: string;
      iconUrl?: string;
      category?: string;
      rules?: string;
      welcomeMessage?: string;
      isPrivate?: boolean;
      maxMembers?: number;
      disappearingHours?: number | null;
      guruId?: string;
      memberUserIds?: string[];
    },
  ) {
    const name = (body.name ?? '').trim();
    if (!name) throw new BadRequestException('Group name is required');

    const inviteCode = randomBytes(4).toString('hex').toUpperCase();
    const group = await this.prisma.chatGroup.create({
      data: {
        name,
        description: body.description?.trim() || null,
        iconUrl: body.iconUrl || null,
        category: body.category?.trim() || 'Satsang & Batch',
        rules: body.rules?.trim() || null,
        welcomeMessage: body.welcomeMessage?.trim() || null,
        isPrivate: body.isPrivate ?? true,
        maxMembers: body.maxMembers && body.maxMembers > 1 ? body.maxMembers : 250,
        disappearingHours: body.disappearingHours ?? null,
        inviteCode,
        inviteExpiresAt: new Date(Date.now() + 7 * 24 * 3600 * 1000),
        type: ChatGroupType.CUSTOM,
        guruId: body.guruId || null,
      },
    });

    if (actorUserId) {
      await this.prisma.chatMember.upsert({
        where: { groupId_userId: { groupId: group.id, userId: actorUserId } },
        update: { groupRole: GroupMemberRole.OWNER },
        create: {
          groupId: group.id,
          userId: actorUserId,
          role: UserRole.ADMIN,
          groupRole: GroupMemberRole.OWNER,
        },
      });
      await this.logAudit(group.id, actorUserId, 'CREATE_GROUP', `Created group "${group.name}"`);
    }

    const uniqueMembers = Array.from(new Set(body.memberUserIds || [])).filter((id) => id && id !== actorUserId);
    for (const uid of uniqueMembers) {
      await this.prisma.chatMember.upsert({
        where: { groupId_userId: { groupId: group.id, userId: uid } },
        update: {},
        create: {
          groupId: group.id,
          userId: uid,
          role: UserRole.SWAMI,
          groupRole: GroupMemberRole.MEMBER,
        },
      });
    }

    return group;
  }

  async updateGroupSettings(
    groupId: string,
    actorUserId: string | undefined,
    body: {
      name?: string;
      description?: string | null;
      iconUrl?: string | null;
      category?: string | null;
      rules?: string | null;
      welcomeMessage?: string | null;
      isPrivate?: boolean;
      maxMembers?: number;
      disappearingHours?: number | null;
      adminOnlyMode?: boolean;
      pinnedMessageId?: string | null;
      regenerateInvite?: boolean;
      revokeInvite?: boolean;
    },
  ) {
    if (actorUserId) {
      await this.requirePrivilegedRole(groupId, actorUserId, false);
    }
    const existing = await this.prisma.chatGroup.findUnique({ where: { id: groupId } });
    if (!existing) throw new NotFoundException('Group not found');

    const nextInvite = body.revokeInvite
      ? null
      : body.regenerateInvite
        ? randomBytes(4).toString('hex').toUpperCase()
        : undefined;

    const updated = await this.prisma.chatGroup.update({
      where: { id: groupId },
      data: {
        ...(body.name?.trim() ? { name: body.name.trim() } : {}),
        ...(body.description !== undefined ? { description: body.description?.trim() || null } : {}),
        ...(body.iconUrl !== undefined ? { iconUrl: body.iconUrl } : {}),
        ...(body.category !== undefined ? { category: body.category?.trim() || null } : {}),
        ...(body.rules !== undefined ? { rules: body.rules?.trim() || null } : {}),
        ...(body.welcomeMessage !== undefined
          ? { welcomeMessage: body.welcomeMessage?.trim() || null }
          : {}),
        ...(typeof body.isPrivate === 'boolean' ? { isPrivate: body.isPrivate } : {}),
        ...(typeof body.maxMembers === 'number' ? { maxMembers: body.maxMembers } : {}),
        ...(body.disappearingHours !== undefined ? { disappearingHours: body.disappearingHours } : {}),
        ...(typeof body.adminOnlyMode === 'boolean' ? { adminOnlyMode: body.adminOnlyMode } : {}),
        ...(body.pinnedMessageId !== undefined ? { pinnedMessageId: body.pinnedMessageId } : {}),
        ...(nextInvite !== undefined
          ? {
              inviteCode: nextInvite,
              inviteExpiresAt: nextInvite ? new Date(Date.now() + 7 * 24 * 3600 * 1000) : null,
            }
          : {}),
      },
    });

    if (actorUserId) {
      await this.logAudit(groupId, actorUserId, 'UPDATE_GROUP_SETTINGS', `Updated "${updated.name}"`);
    }
    return updated;
  }

  async getGroupInfo(groupId: string, actorUserId?: string) {
    if (actorUserId) {
      await this.requireMembership(groupId, actorUserId);
    }
    const group = await this.prisma.chatGroup.findUnique({
      where: { id: groupId },
      include: {
        guru: true,
        members: {
          include: {
            user: {
              select: { id: true, fullName: true, mobile: true, photoUrl: true, role: true },
            },
          },
          orderBy: { joinedAt: 'asc' },
        },
        joinRequests: {
          where: { status: JoinRequestStatus.PENDING },
          include: {
            user: { select: { id: true, fullName: true, mobile: true, photoUrl: true } },
          },
          orderBy: { createdAt: 'desc' },
        },
      },
    });
    if (!group) throw new NotFoundException('Group not found');
    return group;
  }

  async updateMemberRole(groupId: string, targetUserId: string, groupRole: GroupMemberRole, actorUserId?: string) {
    if (actorUserId) {
      await this.requirePrivilegedRole(groupId, actorUserId, false);
    }
    const member = await this.prisma.chatMember.update({
      where: { groupId_userId: { groupId, userId: targetUserId } },
      data: { groupRole },
    });
    if (actorUserId) {
      await this.logAudit(groupId, actorUserId, 'UPDATE_ROLE', `Set ${targetUserId} to ${groupRole}`);
    }
    return member;
  }

  async requestJoinByInvite(inviteCode: string, userId: string, note?: string) {
    const group = await this.prisma.chatGroup.findUnique({ where: { inviteCode: inviteCode.trim().toUpperCase() } });
    if (!group) throw new NotFoundException('Invalid invite code');
    if (group.inviteExpiresAt && group.inviteExpiresAt.getTime() < Date.now()) {
      throw new BadRequestException('Invite link has expired');
    }
    return this.prisma.chatJoinRequest.upsert({
      where: { groupId_userId: { groupId: group.id, userId } },
      update: { status: JoinRequestStatus.PENDING, note: note?.trim() || null },
      create: { groupId: group.id, userId, note: note?.trim() || null },
    });
  }

  async reviewJoinRequest(groupId: string, requestId: string, approve: boolean, actorUserId?: string) {
    if (actorUserId) {
      await this.requirePrivilegedRole(groupId, actorUserId, true);
    }
    const req = await this.prisma.chatJoinRequest.findUnique({ where: { id: requestId } });
    if (!req || req.groupId !== groupId) throw new NotFoundException('Join request not found');

    const updated = await this.prisma.chatJoinRequest.update({
      where: { id: requestId },
      data: {
        status: approve ? JoinRequestStatus.APPROVED : JoinRequestStatus.REJECTED,
        reviewedBy: actorUserId || null,
      },
    });

    if (approve) {
      await this.prisma.chatMember.upsert({
        where: { groupId_userId: { groupId, userId: req.userId } },
        update: { isRestricted: false },
        create: {
          groupId,
          userId: req.userId,
          role: UserRole.SWAMI,
          groupRole: GroupMemberRole.MEMBER,
        },
      });
    }
    return updated;
  }

  async listMessages(groupId: string, take?: string) {
    return this.prisma.chatMessage.findMany({
      where: {
        groupId,
        OR: [{ expiresAt: null }, { expiresAt: { gt: new Date() } }],
      },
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

  async sendMessage(
    groupId: string,
    body: {
      senderId: string;
      msgType?: ChatMessageType;
      content?: string;
      mediaUrl?: string;
      latitude?: number;
      longitude?: number;
      placeLabel?: string;
      replyToId?: string;
      forwardedFrom?: string;
      mentionsJson?: unknown;
      liveDurationMins?: number;
    },
  ) {
    const grp = await this.prisma.chatGroup.findUnique({ where: { id: groupId } });
    if (!grp) throw new NotFoundException('Group not found');
    const senderUser = await this.prisma.user.findUnique({ where: { id: body.senderId } });
    if (!senderUser) throw new ForbiddenException('Sender not found');

    const member = await this.prisma.chatMember.findUnique({
      where: { groupId_userId: { groupId, userId: body.senderId } },
    });
    if (member?.isRestricted) {
      throw new ForbiddenException('You are restricted from sending messages in this group');
    }
    if (grp.adminOnlyMode && senderUser.role === UserRole.SWAMI) {
      throw new ForbiddenException('Only Admin & Guru can send messages in this group');
    }

    const msgType = body.msgType ?? ChatMessageType.TEXT;
    const expiresAt = grp.disappearingHours
      ? new Date(Date.now() + grp.disappearingHours * 3600 * 1000)
      : null;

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
        forwardedFrom: body.forwardedFrom || null,
        mentionsJson: (body.mentionsJson ?? undefined) as any,
        expiresAt,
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

    const fullMsg = { ...message, liveShare, groupName: grp.name };
    this.gateway.emitChatMessage(groupId, fullMsg as unknown as Record<string, unknown>);
    return fullMsg;
  }

  async editMessage(messageId: string, actorUserId: string | undefined, content: string) {
    const msg = await this.prisma.chatMessage.findUnique({ where: { id: messageId } });
    if (!msg) throw new NotFoundException('Message not found');
    if (actorUserId && msg.senderId !== actorUserId) {
      throw new ForbiddenException('You can only edit your own messages');
    }
    return this.prisma.chatMessage.update({
      where: { id: messageId },
      data: { content: content.trim(), editedAt: new Date() },
      include: {
        sender: { select: { id: true, fullName: true, mobile: true, photoUrl: true, role: true } },
        replyTo: { include: { sender: { select: { id: true, fullName: true } } } },
      },
    });
  }

  async toggleReaction(messageId: string, userId: string, emoji: string) {
    const msg = await this.prisma.chatMessage.findUnique({ where: { id: messageId } });
    if (!msg) throw new NotFoundException('Message not found');
    const map: Record<string, string[]> =
      msg.reactionsJson && typeof msg.reactionsJson === 'object'
        ? JSON.parse(JSON.stringify(msg.reactionsJson))
        : {};
    const users = Array.isArray(map[emoji]) ? [...map[emoji]] : [];
    const idx = users.indexOf(userId);
    if (idx >= 0) {
      users.splice(idx, 1);
    } else {
      users.push(userId);
    }
    if (users.length === 0) {
      delete map[emoji];
    } else {
      map[emoji] = users;
    }
    return this.prisma.chatMessage.update({
      where: { id: messageId },
      data: { reactionsJson: map as any },
    });
  }

  async toggleStar(messageId: string) {
    const msg = await this.prisma.chatMessage.findUnique({ where: { id: messageId } });
    if (!msg) throw new NotFoundException('Message not found');
    return this.prisma.chatMessage.update({
      where: { id: messageId },
      data: { isStarred: !msg.isStarred },
    });
  }

  async togglePin(messageId: string, actorUserId?: string) {
    const msg = await this.prisma.chatMessage.findUnique({ where: { id: messageId } });
    if (!msg) throw new NotFoundException('Message not found');
    if (actorUserId) {
      await this.requirePrivilegedRole(msg.groupId, actorUserId, true);
    }
    const nextPinned = !msg.isPinned;
    const updated = await this.prisma.chatMessage.update({
      where: { id: messageId },
      data: { isPinned: nextPinned },
    });
    await this.prisma.chatGroup.update({
      where: { id: msg.groupId },
      data: { pinnedMessageId: nextPinned ? messageId : null },
    });
    return updated;
  }

  async getActiveLiveLocations(groupId: string) {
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

  async updateLiveLocation(shareId: string, latitude: number, longitude: number) {
    const updated = await this.prisma.liveLocationShare.update({
      where: { id: shareId },
      data: { latitude, longitude },
      include: {
        user: { select: { id: true, fullName: true, mobile: true, photoUrl: true } },
      },
    });
    this.gateway.emitLiveLocation(updated.groupId, updated as unknown as Record<string, unknown>);
    return updated;
  }

  async stopLiveLocation(shareId: string) {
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

  async deleteMessage(messageId: string, actorUserId?: string) {
    const msg = await this.prisma.chatMessage.findUnique({ where: { id: messageId } });
    if (!msg) throw new NotFoundException('Message not found');
    if (actorUserId && msg.senderId !== actorUserId) {
      await this.requirePrivilegedRole(msg.groupId, actorUserId, true);
    }
    return this.prisma.chatMessage.update({
      where: { id: messageId },
      data: { isDeleted: true, content: 'This message was deleted', mediaUrl: null },
    });
  }
}