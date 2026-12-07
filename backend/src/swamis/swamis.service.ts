import { Injectable, NotFoundException } from '@nestjs/common';
import { AlertStatus, AlertType, ChatGroupType, UserRole } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import { FcmPushService } from '../realtime/fcm-push.service';
import { SwamiGateway } from '../realtime/swami.gateway';

@Injectable()
export class SwamisService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly gateway: SwamiGateway,
    private readonly fcmPush: FcmPushService,
  ) {}

  private haversineMeters(lat1: number, lng1: number, lat2: number, lng2: number): number {
    const R = 6371000;
    const toRad = (deg: number) => (deg * Math.PI) / 180;
    const dLat = toRad(lat2 - lat1);
    const dLng = toRad(lng2 - lng1);
    const a =
      Math.sin(dLat / 2) ** 2 +
      Math.cos(toRad(lat1)) * Math.cos(toRad(lat2)) * Math.sin(dLng / 2) ** 2;
    return 2 * R * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
  }

  async listGuruGroups() {
    return this.prisma.guruGroup.findMany({
      include: { _count: { select: { swamis: true } } },
      orderBy: { createdAt: 'asc' },
    });
  }

  async createGuruGroup(dto: {
    guruName: string;
    guruMobile: string;
    batchName: string;
    templeLocation?: string;
  }) {
    const guruUser = await this.prisma.user.upsert({
      where: { mobile: dto.guruMobile.trim() },
      update: { fullName: dto.guruName.trim(), role: UserRole.GURU },
      create: {
        fullName: dto.guruName.trim(),
        mobile: dto.guruMobile.trim(),
        role: UserRole.GURU,
        safetyPinHash: '1234',
      },
    });

    const guru = await this.prisma.guruGroup.create({
      data: {
        guruName: dto.guruName.trim(),
        guruMobile: dto.guruMobile.trim(),
        batchName: dto.batchName.trim(),
        templeLocation: dto.templeLocation?.trim() || null,
        leaderUserId: guruUser.id,
      },
    });

    const chat = await this.prisma.chatGroup.create({
      data: {
        name: `${guru.batchName} Group`,
        type: ChatGroupType.GURU_BATCH,
        guruId: guru.id,
      },
    });

    await this.prisma.chatMember.upsert({
      where: { groupId_userId: { groupId: chat.id, userId: guruUser.id } },
      update: {},
      create: { groupId: chat.id, userId: guruUser.id, role: UserRole.GURU },
    });

    return guru;
  }

  async listSwamis(guruId?: string) {
    return this.prisma.swamiProfile.findMany({
      where: guruId ? { guruId } : undefined,
      include: {
        user: {
          select: { id: true, fullName: true, mobile: true, photoUrl: true, role: true },
        },
        guru: true,
        alerts: {
          where: { status: AlertStatus.OPEN },
          orderBy: { createdAt: 'desc' },
          take: 3,
        },
      },
      orderBy: { updatedAt: 'desc' },
    });
  }

  async getSwamiById(swamiId: string) {
    const swami = await this.prisma.swamiProfile.findUnique({
      where: { id: swamiId },
      include: {
        user: true,
        guru: true,
        alerts: { orderBy: { createdAt: 'desc' }, take: 15 },
      },
    });
    if (!swami) throw new NotFoundException('Swami not found');
    return swami;
  }

  async updateTelemetry(dto: {
    swamiId: string;
    latitude: number;
    longitude: number;
    batteryPercent: number;
    isCharging?: boolean;
    isGpsOn?: boolean;
  }) {
    const swami = await this.prisma.swamiProfile.findUnique({
      where: { id: dto.swamiId },
      include: { user: true, guru: true },
    });
    if (!swami) throw new NotFoundException('Swami profile not found');

    const now = new Date();
    await this.prisma.swamiProfile.update({
      where: { id: swami.id },
      data: {
        lastLat: dto.latitude,
        lastLng: dto.longitude,
        batteryPercent: dto.batteryPercent,
        isCharging: dto.isCharging ?? false,
        isGpsOn: dto.isGpsOn ?? true,
        lastSeenAt: now,
      },
    });

    await this.prisma.liveTelemetry.create({
      data: {
        swamiId: swami.id,
        latitude: dto.latitude,
        longitude: dto.longitude,
        batteryPercent: dto.batteryPercent,
        isCharging: dto.isCharging ?? false,
        isGpsOn: dto.isGpsOn ?? true,
      },
    });

    this.gateway.emitTelemetry(swami.guruId, {
      swamiId: swami.id,
      fullName: swami.user.fullName,
      mobile: swami.user.mobile,
      photoUrl: swami.user.photoUrl,
      guruId: swami.guruId,
      latitude: dto.latitude,
      longitude: dto.longitude,
      batteryPercent: dto.batteryPercent,
      isCharging: dto.isCharging ?? false,
      isGpsOn: dto.isGpsOn ?? true,
      updatedAt: now.toISOString(),
    });

    const triggeredAlerts: unknown[] = [];

    // 1. Low Battery Alert (<= 20% and not charging)
    if (dto.batteryPercent <= 20 && !dto.isCharging) {
      const recentBatteryAlert = await this.prisma.securityAlert.findFirst({
        where: {
          swamiId: swami.id,
          type: AlertType.LOW_BATTERY,
          status: AlertStatus.OPEN,
          createdAt: { gte: new Date(Date.now() - 15 * 60 * 1000) },
        },
      });
      if (!recentBatteryAlert) {
        const alert = await this.prisma.securityAlert.create({
          data: {
            swamiId: swami.id,
            type: AlertType.LOW_BATTERY,
            message: `${swami.user.fullName} mobile battery is critically low (${dto.batteryPercent}%)`,
            latitude: dto.latitude,
            longitude: dto.longitude,
            batteryPercent: dto.batteryPercent,
          },
          include: { swami: { include: { user: true } } },
        });
        const guruManagers = swami.guruId
      ? await this.prisma.user.findMany({
          where: { managedGurus: { some: { id: swami.guruId } } },
          select: { fcmToken: true },
        })
      : [];
    await this.fcmPush.sendUrgentAlertPush(
      [swami.user?.fcmToken, ...guruManagers.map((u) => u.fcmToken)],
      `URGENT ALERT: ${alert.type}`,
      alert.message,
      { type: String(alert.type), swamiId: swami.id, alertId: alert.id },
    );
    this.gateway.emitSecurityAlert(swami.guruId, alert as unknown as Record<string, unknown>);
        triggeredAlerts.push(alert);
      }
    }

    // 2. Sannidhanam Night Guard Geofence Breach Check (skipped if active Pooja Travel Pass)
    const hasActiveTravelPass =
      swami.poojaTravelPassUntil && swami.poojaTravelPassUntil.getTime() > now.getTime();

    if (!hasActiveTravelPass) {
      const armedZones = await this.prisma.safeZoneGuard.findMany({
        where: {
          isArmed: true,
          OR: [{ guruId: null }, ...(swami.guruId ? [{ guruId: swami.guruId }] : [])],
        },
      });

      for (const zone of armedZones) {
        if (!this.isWithinTimeWindow(now, zone.activeFrom, zone.activeTo)) continue;
        const dist = this.haversineMeters(
          dto.latitude,
          dto.longitude,
          zone.centerLat,
          zone.centerLng,
        );
        if (dist > zone.radiusMeters) {
          const recentBreach = await this.prisma.securityAlert.findFirst({
            where: {
              swamiId: swami.id,
              type: AlertType.GEOFENCE_BREACH,
              status: AlertStatus.OPEN,
              createdAt: { gte: new Date(Date.now() - 2 * 60 * 1000) },
            },
          });
          if (!recentBreach) {
            const alert = await this.prisma.securityAlert.create({
              data: {
                swamiId: swami.id,
                type: AlertType.GEOFENCE_BREACH,
                message: `THEFT ALERT: ${swami.user.fullName} mobile crossed ${zone.zoneName} (${Math.round(dist)}m away)`,
                latitude: dto.latitude,
                longitude: dto.longitude,
                distanceMeters: Math.round(dist),
                batteryPercent: dto.batteryPercent,
              },
              include: { swami: { include: { user: true } } },
            });
            this.gateway.emitSecurityAlert(
              swami.guruId,
              alert as unknown as Record<string, unknown>,
            );
            this.gateway.emitRemoteSiren(swami.id, {
              reason: 'GEOFENCE_BREACH',
              zoneName: zone.zoneName,
              distanceMeters: Math.round(dist),
            });
            triggeredAlerts.push(alert);
          }
        }
      }
    }

    return { ok: true, triggeredAlerts };
  }

  async triggerSwamiAlert(dto: {
    swamiId: string;
    type: AlertType;
    message?: string;
    latitude?: number;
    longitude?: number;
    batteryPercent?: number;
  }) {
    const swami = await this.prisma.swamiProfile.findUnique({
      where: { id: dto.swamiId },
      include: { user: true },
    });
    if (!swami) throw new NotFoundException('Swami not found');

    const alert = await this.prisma.securityAlert.create({
      data: {
        swamiId: swami.id,
        type: dto.type,
        message:
          dto.message ||
          `${dto.type} alert triggered by ${swami.user.fullName}`,
        latitude: dto.latitude ?? swami.lastLat,
        longitude: dto.longitude ?? swami.lastLng,
        batteryPercent: dto.batteryPercent ?? swami.batteryPercent,
      },
      include: { swami: { include: { user: true } } },
    });

    const guruManagers = swami.guruId
      ? await this.prisma.user.findMany({
          where: { managedGurus: { some: { id: swami.guruId } } },
          select: { fcmToken: true },
        })
      : [];
    await this.fcmPush.sendUrgentAlertPush(
      [swami.user?.fcmToken, ...guruManagers.map((u) => u.fcmToken)],
      `URGENT ALERT: ${alert.type}`,
      alert.message,
      { type: String(alert.type), swamiId: swami.id, alertId: alert.id },
    );
    this.gateway.emitSecurityAlert(swami.guruId, alert as unknown as Record<string, unknown>);
    return alert;
  }

  private parseMinutes(hhmm?: string | null): number | null {
    if (!hhmm || !hhmm.includes(':')) return null;
    const [hStr, mStr] = hhmm.trim().split(':');
    const h = Number(hStr);
    const m = Number(mStr);
    if (Number.isNaN(h) || Number.isNaN(m) || h < 0 || h > 23 || m < 0 || m > 59) return null;
    return h * 60 + m;
  }

  private isWithinTimeWindow(now: Date, activeFrom?: string | null, activeTo?: string | null): boolean {
    const startMins = this.parseMinutes(activeFrom);
    const endMins = this.parseMinutes(activeTo);
    if (startMins === null || endMins === null) return true;
    const curMins = now.getHours() * 60 + now.getMinutes();
    if (startMins === endMins) return true;
    if (startMins < endMins) {
      return curMins >= startMins && curMins <= endMins;
    }
    return curMins >= startMins || curMins <= endMins;
  }
  async setSleepGuard(swamiId: string, armed: boolean) {
    return this.prisma.swamiProfile.update({
      where: { id: swamiId },
      data: { sleepGuardArmed: armed },
    });
  }

  async setPoojaTravelPass(swamiId: string, hours: number) {
    const until = hours > 0 ? new Date(Date.now() + hours * 3600 * 1000) : null;
    return this.prisma.swamiProfile.update({
      where: { id: swamiId },
      data: { poojaTravelPassUntil: until },
    });
  }

  async updateSwamiProfile(
    swamiId: string,
    dto: {
      fullName?: string;
      photoUrl?: string | null;
      deekshaDays?: number;
      guruId?: string | null;
      aadhaarLast4?: string | null;
      aadhaarPdfUrl?: string | null;
      aadhaarPdfName?: string | null;
      bloodGroup?: string | null;
      healthNotes?: string | null;
      nomineeName?: string;
      nomineePhone?: string;
      dateOfBirth?: string | null;
    },
  ) {
    const existing = await this.prisma.swamiProfile.findUnique({
      where: { id: swamiId },
      include: { user: true },
    });
    if (!existing) throw new NotFoundException('Swami not found');

    if (dto.fullName || dto.photoUrl !== undefined) {
      await this.prisma.user.update({
        where: { id: existing.userId },
        data: {
          ...(dto.fullName ? { fullName: dto.fullName.trim() } : {}),
          ...(dto.photoUrl !== undefined ? { photoUrl: dto.photoUrl } : {}),
        },
      });
    }

    const updated = await this.prisma.swamiProfile.update({
      where: { id: swamiId },
      data: {
        ...(typeof dto.deekshaDays === 'number' ? { deekshaDays: dto.deekshaDays } : {}),
        ...(dto.guruId !== undefined ? { guruId: dto.guruId } : {}),
        ...(dto.aadhaarLast4 !== undefined ? { aadhaarLast4: dto.aadhaarLast4 } : {}),
        ...(dto.aadhaarPdfUrl !== undefined ? { aadhaarPdfUrl: dto.aadhaarPdfUrl } : {}),
        ...(dto.aadhaarPdfName !== undefined ? { aadhaarPdfName: dto.aadhaarPdfName } : {}),
        ...(dto.bloodGroup !== undefined ? { bloodGroup: dto.bloodGroup } : {}),
        ...(dto.healthNotes !== undefined ? { healthNotes: dto.healthNotes } : {}),
        ...(dto.nomineeName ? { nomineeName: dto.nomineeName.trim() } : {}),
        ...(dto.nomineePhone ? { nomineePhone: dto.nomineePhone.trim() } : {}),
        ...(dto.dateOfBirth !== undefined
          ? { dateOfBirth: dto.dateOfBirth ? new Date(dto.dateOfBirth) : null }
          : {}),
      },
      include: { user: true, guru: true },
    });

    return updated;
  }

  async updateGuruGroup(
    guruId: string,
    dto: {
      guruName?: string;
      guruMobile?: string;
      batchName?: string;
      templeLocation?: string | null;
    },
  ) {
    const existing = await this.prisma.guruGroup.findUnique({ where: { id: guruId } });
    if (!existing) throw new NotFoundException('Guru group not found');

    const updated = await this.prisma.guruGroup.update({
      where: { id: guruId },
      data: {
        ...(dto.guruName !== undefined && dto.guruName.trim()
          ? { guruName: dto.guruName.trim() }
          : {}),
        ...(dto.guruMobile !== undefined && dto.guruMobile.trim()
          ? { guruMobile: dto.guruMobile.trim() }
          : {}),
        ...(dto.batchName !== undefined && dto.batchName.trim()
          ? { batchName: dto.batchName.trim() }
          : {}),
        ...(dto.templeLocation !== undefined
          ? { templeLocation: dto.templeLocation?.trim() || null }
          : {}),
      },
      include: { _count: { select: { swamis: true } } },
    });

    if (existing.leaderUserId && dto.guruName?.trim()) {
      await this.prisma.user
        .update({
          where: { id: existing.leaderUserId },
          data: { fullName: dto.guruName.trim() },
        })
        .catch(() => {});
    }

    if (dto.batchName?.trim()) {
      await this.prisma.chatGroup
        .updateMany({
          where: { guruId, type: ChatGroupType.GURU_BATCH },
          data: { name: `${updated.batchName} Group` },
        })
        .catch(() => {});
    }

    return updated;
  }
}