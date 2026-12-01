import { Body, Controller, Delete, Get, Param, Post, Query } from '@nestjs/common';
import { EventType } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import { SwamiGateway } from '../realtime/swami.gateway';

@Controller('events')
export class EventsController {
  constructor(
    private readonly prisma: PrismaService,
    private readonly gateway: SwamiGateway,
  ) {}

  @Get()
  listEvents(@Query('guruId') guruId?: string) {
    return this.prisma.deekshaEvent.findMany({
      where: guruId ? { OR: [{ guruId: null }, { guruId }] } : undefined,
      include: { guru: true },
      orderBy: { eventDate: 'asc' },
    });
  }

  @Post()
  async createEvent(
    @Body()
    body: {
      title: string;
      description?: string;
      eventType?: EventType;
      eventDate: string;
      endTime?: string;
      venueName: string;
      latitude?: number;
      longitude?: number;
      hostName?: string;
      hostMobile?: string;
      reminderBeforeMins?: number;
      guruId?: string;
      createdById?: string;
    },
  ) {
    const event = await this.prisma.deekshaEvent.create({
      data: {
        title: body.title.trim(),
        description: body.description?.trim() || null,
        eventType: body.eventType ?? EventType.POOJA,
        eventDate: new Date(body.eventDate),
        endTime: body.endTime ? new Date(body.endTime) : null,
        venueName: body.venueName.trim(),
        latitude: body.latitude ?? null,
        longitude: body.longitude ?? null,
        hostName: body.hostName?.trim() || null,
        hostMobile: body.hostMobile?.trim() || null,
        reminderBeforeMins: body.reminderBeforeMins ?? 60,
        guruId: body.guruId || null,
        createdById: body.createdById || null,
      },
      include: { guru: true },
    });

    this.gateway.emitEventReminder(event.guruId, {
      action: 'NEW_EVENT',
      event,
    });

    return event;
  }

  @Post(':eventId/remind-now')
  async sendReminderNow(@Param('eventId') eventId: string) {
    const event = await this.prisma.deekshaEvent.findUnique({
      where: { id: eventId },
      include: { guru: true },
    });
    if (!event) return { ok: false };

    this.gateway.emitEventReminder(event.guruId, {
      action: 'REMIND_NOW',
      event,
      sentAt: new Date().toISOString(),
    });
    return { ok: true, event };
  }

  @Delete(':eventId')
  deleteEvent(@Param('eventId') eventId: string) {
    return this.prisma.deekshaEvent.delete({ where: { id: eventId } });
  }
}