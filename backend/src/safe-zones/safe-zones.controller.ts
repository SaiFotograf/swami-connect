import { Body, Controller, Delete, Get, Param, Patch, Post, Query } from '@nestjs/common';
import { AlertStatus, AlertType } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import { FcmPushService } from '../realtime/fcm-push.service';
import { SwamiGateway } from '../realtime/swami.gateway';

@Controller('safe-zones')
export class SafeZonesController {
  constructor(
    private readonly prisma: PrismaService,
    private readonly gateway: SwamiGateway,
    private readonly fcmPush: FcmPushService,
  ) {}

  @Get()
  listZones(@Query('guruId') guruId?: string) {
    return this.prisma.safeZoneGuard.findMany({
      where: guruId ? { OR: [{ guruId: null }, { guruId }] } : undefined,
      orderBy: { createdAt: 'desc' },
    });
  }

  @Post()
  createZone(
    @Body()
    body: {
      zoneName: string;
      centerLat: number;
      centerLng: number;
      radiusMeters?: number;
      activeFrom?: string;
      activeTo?: string;
      isArmed?: boolean;
      guruId?: string;
    },
  ) {
    return this.prisma.safeZoneGuard.create({
      data: {
        zoneName: body.zoneName.trim(),
        centerLat: body.centerLat,
        centerLng: body.centerLng,
        radiusMeters: body.radiusMeters ?? 100,
        activeFrom: body.activeFrom ?? '22:00',
        activeTo: body.activeTo ?? '04:30',
        isArmed: body.isArmed ?? true,
        guruId: body.guruId || null,
      },
    });
  }

  @Patch(':zoneId/arm')
  toggleArm(
    @Param('zoneId') zoneId: string,
    @Body() body: { isArmed: boolean; radiusMeters?: number },
  ) {
    return this.prisma.safeZoneGuard.update({
      where: { id: zoneId },
      data: {
        isArmed: body.isArmed,
        ...(body.radiusMeters ? { radiusMeters: body.radiusMeters } : {}),
      },
    });
  }

  @Get('alerts')
  listAlerts(@Query('status') status?: AlertStatus) {
    return this.prisma.securityAlert.findMany({
      where: status ? { status } : undefined,
      include: {
        swami: {
          include: {
            user: { select: { id: true, fullName: true, mobile: true, photoUrl: true } },
            guru: true,
          },
        },
      },
      orderBy: { createdAt: 'desc' },
      take: 60,
    });
  }

  @Patch('alerts/:alertId/resolve')
  resolveAlert(@Param('alertId') alertId: string) {
    return this.prisma.securityAlert.update({
      where: { id: alertId },
      data: { status: AlertStatus.RESOLVED, resolvedAt: new Date() },
    });
  }

  @Post('remote-siren/:swamiId')
  async ringRemoteSiren(
    @Param('swamiId') swamiId: string,
    @Body() body: { reason?: string },
  ) {
    const alert = await this.prisma.securityAlert.create({
      data: {
        swamiId,
        type: AlertType.REMOTE_SIREN,
        message: body.reason || 'Admin triggered Remote Anti-Theft Siren',
      },
    });
    const swamiUser = await this.prisma.swamiProfile.findUnique({ where: { id: swamiId }, include: { user: true } });
    await this.fcmPush.sendUrgentAlertPush(
      [swamiUser?.user?.fcmToken],
      'ANTI-THEFT SIREN ACTIVE',
      body.reason || 'Admin triggered Remote Anti-Theft Siren',
      { type: 'REMOTE_SIREN', swamiId, alertId: alert.id },
    );
    this.gateway.emitSecurityAlert(swamiUser?.guruId, alert as unknown as Record<string, unknown>);
    this.gateway.emitRemoteSiren(swamiId, {
      reason: body.reason || 'REMOTE_SIREN',
      alertId: alert.id,
      triggeredAt: new Date().toISOString(),
    });
    return { ok: true, alert };
  }

  @Patch(':zoneId')
  updateZone(
    @Param('zoneId') zoneId: string,
    @Body()
    body: {
      zoneName?: string;
      centerLat?: number;
      centerLng?: number;
      radiusMeters?: number;
      activeFrom?: string;
      activeTo?: string;
      isArmed?: boolean;
      guruId?: string | null;
    },
  ) {
    return this.prisma.safeZoneGuard.update({
      where: { id: zoneId },
      data: {
        ...(body.zoneName !== undefined && body.zoneName.trim()
          ? { zoneName: body.zoneName.trim() }
          : {}),
        ...(typeof body.centerLat === 'number' ? { centerLat: body.centerLat } : {}),
        ...(typeof body.centerLng === 'number' ? { centerLng: body.centerLng } : {}),
        ...(typeof body.radiusMeters === 'number' ? { radiusMeters: body.radiusMeters } : {}),
        ...(body.activeFrom !== undefined ? { activeFrom: body.activeFrom.trim() } : {}),
        ...(body.activeTo !== undefined ? { activeTo: body.activeTo.trim() } : {}),
        ...(typeof body.isArmed === 'boolean' ? { isArmed: body.isArmed } : {}),
        ...(body.guruId !== undefined ? { guruId: body.guruId || null } : {}),
      },
    });
  }

  @Delete(':zoneId')
  async deleteZone(@Param('zoneId') zoneId: string) {
    await this.prisma.safeZoneGuard.delete({ where: { id: zoneId } });
    return { deleted: true, id: zoneId };
  }
}