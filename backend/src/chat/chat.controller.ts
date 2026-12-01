import { Body, Controller, Delete, Get, Headers, Param, Patch, Post, Query } from '@nestjs/common';
import { ChatMessageType, GroupMemberRole } from '@prisma/client';
import { ChatService } from './chat.service';

@Controller('chat')
export class ChatController {
  constructor(private readonly chatService: ChatService) {}

  @Get('groups')
  listGroups(@Headers('x-user-id') userId?: string) {
    return this.chatService.listGroups(userId);
  }

  @Post('groups')
  createCustomGroup(
    @Headers('x-user-id') actorUserId: string | undefined,
    @Body()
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
    return this.chatService.createGroup(actorUserId, body);
  }

  @Get('groups/:groupId/info')
  getGroupInfo(@Param('groupId') groupId: string, @Headers('x-user-id') actorUserId?: string) {
    return this.chatService.getGroupInfo(groupId, actorUserId);
  }

  @Patch('groups/:groupId/settings')
  updateGroupSettings(
    @Param('groupId') groupId: string,
    @Headers('x-user-id') actorUserId: string | undefined,
    @Body()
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
    return this.chatService.updateGroupSettings(groupId, actorUserId, body);
  }

  @Patch('groups/:groupId/members/:userId/role')
  updateMemberRole(
    @Param('groupId') groupId: string,
    @Param('userId') targetUserId: string,
    @Headers('x-user-id') actorUserId: string | undefined,
    @Body() body: { groupRole: GroupMemberRole },
  ) {
    return this.chatService.updateMemberRole(groupId, targetUserId, body.groupRole, actorUserId);
  }

  @Post('invites/request')
  requestJoinByInvite(
    @Body() body: { inviteCode: string; userId: string; note?: string },
  ) {
    return this.chatService.requestJoinByInvite(body.inviteCode, body.userId, body.note);
  }

  @Patch('groups/:groupId/join-requests/:requestId')
  reviewJoinRequest(
    @Param('groupId') groupId: string,
    @Param('requestId') requestId: string,
    @Headers('x-user-id') actorUserId: string | undefined,
    @Body() body: { approve: boolean },
  ) {
    return this.chatService.reviewJoinRequest(groupId, requestId, Boolean(body.approve), actorUserId);
  }

  @Get('groups/:groupId/messages')
  listMessages(@Param('groupId') groupId: string, @Query('take') take?: string) {
    return this.chatService.listMessages(groupId, take);
  }

  @Post('groups/:groupId/messages')
  sendMessage(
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
      forwardedFrom?: string;
      mentionsJson?: unknown;
      liveDurationMins?: number;
    },
  ) {
    return this.chatService.sendMessage(groupId, body);
  }

  @Patch('messages/:messageId')
  editMessage(
    @Param('messageId') messageId: string,
    @Headers('x-user-id') actorUserId: string | undefined,
    @Body() body: { content: string },
  ) {
    return this.chatService.editMessage(messageId, actorUserId, body.content);
  }

  @Post('messages/:messageId/react')
  toggleReaction(
    @Param('messageId') messageId: string,
    @Body() body: { userId: string; emoji: string },
  ) {
    return this.chatService.toggleReaction(messageId, body.userId, body.emoji);
  }

  @Patch('messages/:messageId/star')
  toggleStar(@Param('messageId') messageId: string) {
    return this.chatService.toggleStar(messageId);
  }

  @Patch('messages/:messageId/pin')
  togglePin(@Param('messageId') messageId: string, @Headers('x-user-id') actorUserId?: string) {
    return this.chatService.togglePin(messageId, actorUserId);
  }

  @Get('groups/:groupId/live-locations')
  getActiveLiveLocations(@Param('groupId') groupId: string) {
    return this.chatService.getActiveLiveLocations(groupId);
  }

  @Patch('live-locations/:shareId')
  updateLiveLocation(
    @Param('shareId') shareId: string,
    @Body() body: { latitude: number; longitude: number },
  ) {
    return this.chatService.updateLiveLocation(shareId, body.latitude, body.longitude);
  }

  @Patch('live-locations/:shareId/stop')
  stopLiveLocation(@Param('shareId') shareId: string) {
    return this.chatService.stopLiveLocation(shareId);
  }

  @Delete('messages/:messageId')
  deleteMessage(@Param('messageId') messageId: string, @Headers('x-user-id') actorUserId?: string) {
    return this.chatService.deleteMessage(messageId, actorUserId);
  }

  @Get('groups/:groupId/polls')
  listPolls(@Param('groupId') groupId: string, @Headers('x-user-id') actorUserId?: string) {
    return this.chatService.listPolls(groupId, actorUserId);
  }

  @Post('groups/:groupId/polls')
  createPoll(
    @Param('groupId') groupId: string,
    @Headers('x-user-id') actorUserId: string | undefined,
    @Body()
    body: {
      question: string;
      options: string[];
      choiceMode?: 'SINGLE' | 'MULTIPLE';
      isAnonymous?: boolean;
      closesAt?: string;
    },
  ) {
    return this.chatService.createPoll(groupId, actorUserId, body);
  }

  @Post('polls/:pollId/vote')
  votePoll(
    @Param('pollId') pollId: string,
    @Body() body: { userId: string; optionIds: string[] },
  ) {
    return this.chatService.votePoll(pollId, body.userId, body.optionIds || []);
  }

  @Get('groups/:groupId/events')
  listGroupEvents(@Param('groupId') groupId: string, @Headers('x-user-id') actorUserId?: string) {
    return this.chatService.listGroupEvents(groupId, actorUserId);
  }

  @Post('groups/:groupId/events')
  createGroupEvent(
    @Param('groupId') groupId: string,
    @Headers('x-user-id') actorUserId: string | undefined,
    @Body()
    body: {
      title: string;
      description?: string;
      eventDate: string;
      endTime?: string;
      venueName?: string;
      latitude?: number;
      longitude?: number;
      isYatraPlan?: boolean;
      yatraMode?: string;
    },
  ) {
    return this.chatService.createGroupEvent(groupId, actorUserId, body);
  }

  @Post('events/:eventId/rsvp')
  rsvpGroupEvent(
    @Param('eventId') eventId: string,
    @Body() body: { userId: string; status: 'GOING' | 'MAYBE' | 'NOT_GOING' },
  ) {
    return this.chatService.rsvpGroupEvent(eventId, body.userId, body.status);
  }

  @Get('groups/:groupId/announcements')
  listAnnouncements(@Param('groupId') groupId: string, @Headers('x-user-id') actorUserId?: string) {
    return this.chatService.listAnnouncements(groupId, actorUserId);
  }

  @Post('groups/:groupId/announcements')
  createAnnouncement(
    @Param('groupId') groupId: string,
    @Headers('x-user-id') actorUserId: string | undefined,
    @Body() body: { title: string; body: string; badgeLabel?: string; isPinned?: boolean },
  ) {
    return this.chatService.createAnnouncement(groupId, actorUserId, body);
  }

  @Post('reports')
  createReport(
    @Body() body: { reporterId: string; groupId?: string; targetType: 'GROUP' | 'MESSAGE' | 'USER'; targetId: string; reason: string },
  ) {
    return this.chatService.createReport(body.reporterId, body);
  }
  @Get('community')
  listCommunityOverview(@Headers('x-user-id') userId?: string) {
    return this.chatService.listCommunityOverview(userId);
  }

  @Post('groups/:groupId/join')
  joinSubgroup(@Param('groupId') groupId: string, @Body() body: { userId: string }) {
    return this.chatService.joinSubgroup(groupId, body.userId);
  }}
