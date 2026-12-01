import { Body, Controller, Get, Headers, Patch, Post, UnauthorizedException } from '@nestjs/common';
import { ChatGroupType, DeekshaStatus, UserRole } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';

@Controller('auth')
export class AuthController {
  constructor(private readonly prisma: PrismaService) {}

  @Post('login')
  async login(@Body() body: { mobile: string; role?: UserRole }) {
    const mobile = (body.mobile || '').trim();
    if (!mobile) throw new UnauthorizedException('Mobile number is required');

    const user = await this.prisma.user.findUnique({
      where: { mobile },
      include: {
        swamiProfile: { include: { guru: true } },
        managedGurus: true,
      },
    });

    if (!user) {
      throw new UnauthorizedException('Account not found. Please register first.');
    }

    if (body.role && user.role !== body.role && user.role !== UserRole.ADMIN) {
      throw new UnauthorizedException(`This mobile is registered as ${user.role}`);
    }

    return { user };
  }

  @Post('register-swami')
  async registerSwami(
    @Body()
    body: {
      fullName: string;
      mobile: string;
      email?: string;
      photoUrl?: string;
      safetyPin?: string;
      guruId?: string;
      deekshaDays?: number;
      deekshaStartDate?: string;
      aadhaarLast4?: string;
  dob?: string | null;
      aadhaarFrontUrl?: string;
      aadhaarBackUrl?: string;
      aadhaarPdfUrl?: string;
      aadhaarPdfName?: string;
      bloodGroup?: string;
      healthNotes?: string;
      nomineeName: string;
      nomineeRelation: string;
      nomineeMobile: string;
      nomineeAddress?: string;
    },
  ) {
    const mobile = body.mobile.trim();
    const swamiCode = `SWM-${mobile.slice(-4)}-${Math.floor(100 + Math.random() * 900)}`;

    let guruId = body.guruId || null;
    if (!guruId) {
      const firstGuru = await this.prisma.guruGroup.findFirst();
      guruId = firstGuru?.id ?? null;
    }

    const user = await this.prisma.user.upsert({
      where: { mobile },
      update: {
        fullName: body.fullName.trim(),
        email: body.email?.trim() || undefined,
        photoUrl: body.photoUrl ?? undefined,
        safetyPinHash: body.safetyPin?.trim() || '1234',
      },
      create: {
        fullName: body.fullName.trim(),
        mobile,
        email: body.email?.trim() || null,
        role: UserRole.SWAMI,
        photoUrl: body.photoUrl ?? null,
        safetyPinHash: body.safetyPin?.trim() || '1234',
      },
    });

    const profile = await this.prisma.swamiProfile.upsert({
      where: { userId: user.id },
      update: {
        guruId,
        deekshaDays: body.deekshaDays ?? 41,
        deekshaStartDate: body.deekshaStartDate ? new Date(body.deekshaStartDate) : new Date(),
        aadhaarLast4: body.aadhaarLast4?.slice(-4) || null,
        dob: body.dob?.trim() || null,
        aadhaarFrontUrl: body.aadhaarFrontUrl ?? null,
        aadhaarBackUrl: body.aadhaarBackUrl ?? null,
        aadhaarPdfUrl: body.aadhaarPdfUrl ?? null,
        aadhaarPdfName: body.aadhaarPdfName ?? null,
        bloodGroup: body.bloodGroup ?? null,
        healthNotes: body.healthNotes ?? null,
        nomineeName: body.nomineeName.trim(),
        nomineeRelation: body.nomineeRelation.trim(),
        nomineeMobile: body.nomineeMobile.trim(),
        nomineeAddress: body.nomineeAddress?.trim() || null,
        status: DeekshaStatus.ACTIVE,
      },
      create: {
        userId: user.id,
        swamiCode,
        guruId,
        deekshaDays: body.deekshaDays ?? 41,
        deekshaStartDate: body.deekshaStartDate ? new Date(body.deekshaStartDate) : new Date(),
        aadhaarLast4: body.aadhaarLast4?.slice(-4) || null,
        dob: body.dob?.trim() || null,
        aadhaarFrontUrl: body.aadhaarFrontUrl ?? null,
        aadhaarBackUrl: body.aadhaarBackUrl ?? null,
        aadhaarPdfUrl: body.aadhaarPdfUrl ?? null,
        aadhaarPdfName: body.aadhaarPdfName ?? null,
        bloodGroup: body.bloodGroup ?? null,
        healthNotes: body.healthNotes ?? null,
        nomineeName: body.nomineeName.trim(),
        nomineeRelation: body.nomineeRelation.trim(),
        nomineeMobile: body.nomineeMobile.trim(),
        nomineeAddress: body.nomineeAddress?.trim() || null,
        status: DeekshaStatus.ACTIVE,
      },
      include: { guru: true },
    });

    const allGroup = await this.prisma.chatGroup.findFirst({
      where: { type: ChatGroupType.ALL_SWAMIS },
    });
    if (allGroup) {
      await this.prisma.chatMember.upsert({
        where: { groupId_userId: { groupId: allGroup.id, userId: user.id } },
        update: {},
        create: { groupId: allGroup.id, userId: user.id, role: UserRole.SWAMI },
      });
    }

    if (guruId) {
      const guruGroupChat = await this.prisma.chatGroup.findFirst({
        where: { type: ChatGroupType.GURU_BATCH, guruId },
      });
      if (guruGroupChat) {
        await this.prisma.chatMember.upsert({
          where: { groupId_userId: { groupId: guruGroupChat.id, userId: user.id } },
          update: {},
          create: { groupId: guruGroupChat.id, userId: user.id, role: UserRole.SWAMI },
        });
      }
    }

    const fullUser = await this.prisma.user.findUnique({
      where: { id: user.id },
      include: { swamiProfile: { include: { guru: true } } },
    });

    return { user: fullUser, profile };
  }

  @Patch('profile')
  async updateProfile(
    @Headers('x-user-id') userId: string,
    @Body()
    body: {
      fullName?: string;
      photoUrl?: string | null;
      safetyPin?: string;
      guruId?: string | null;
      deekshaDays?: number;
      aadhaarLast4?: string | null;
  dob?: string | null;
      aadhaarPdfUrl?: string | null;
      aadhaarPdfName?: string | null;
      bloodGroup?: string | null;
      healthNotes?: string | null;
      nomineeName?: string;
      nomineeRelation?: string;
      nomineeMobile?: string;
      nomineeAddress?: string | null;
    },
  ) {
    if (!userId) throw new UnauthorizedException('x-user-id header required');

    await this.prisma.user.update({
      where: { id: userId },
      data: {
        ...(body.fullName !== undefined && body.fullName.trim() ? { fullName: body.fullName.trim() } : {}),
        ...(body.photoUrl !== undefined ? { photoUrl: body.photoUrl } : {}),
        ...(body.safetyPin !== undefined && body.safetyPin.trim() ? { safetyPinHash: body.safetyPin.trim() } : {}),
      },
    });

    const existing = await this.prisma.swamiProfile.findUnique({ where: { userId } });
    if (existing) {
      await this.prisma.swamiProfile.update({
        where: { userId },
        data: {
          ...(body.guruId !== undefined ? { guruId: body.guruId } : {}),
          ...(body.deekshaDays !== undefined ? { deekshaDays: body.deekshaDays } : {}),
          ...(body.aadhaarLast4 !== undefined ? { aadhaarLast4: body.aadhaarLast4?.slice(-4) || null } : {}),
          ...(body.dob !== undefined ? { dob: body.dob?.trim() || null } : {}),
          ...(body.aadhaarPdfUrl !== undefined ? { aadhaarPdfUrl: body.aadhaarPdfUrl } : {}),
          ...(body.aadhaarPdfName !== undefined ? { aadhaarPdfName: body.aadhaarPdfName } : {}),
          ...(body.bloodGroup !== undefined ? { bloodGroup: body.bloodGroup } : {}),
          ...(body.healthNotes !== undefined ? { healthNotes: body.healthNotes } : {}),
          ...(body.nomineeName !== undefined ? { nomineeName: body.nomineeName.trim() } : {}),
          ...(body.nomineeRelation !== undefined ? { nomineeRelation: body.nomineeRelation.trim() } : {}),
          ...(body.nomineeMobile !== undefined ? { nomineeMobile: body.nomineeMobile.trim() } : {}),
          ...(body.nomineeAddress !== undefined ? { nomineeAddress: body.nomineeAddress } : {}),
        },
      });
    }

    const user = await this.prisma.user.findUnique({
      where: { id: userId },
      include: { swamiProfile: { include: { guru: true } }, managedGurus: true },
    });
    return { user };
  }

  @Get('me')
  async me(@Headers('x-user-id') userId?: string) {
    if (!userId) throw new UnauthorizedException('x-user-id header required');
    const user = await this.prisma.user.findUnique({
      where: { id: userId },
      include: { swamiProfile: { include: { guru: true } }, managedGurus: true },
    });
    if (!user) throw new UnauthorizedException('User not found');
    return { user };
  }

  @Patch('fcm-token')
  async updateFcmToken(
    @Headers('x-user-id') userId: string,
    @Body() body: { fcmToken: string },
  ) {
    if (!userId) throw new UnauthorizedException('x-user-id header required');
    await this.prisma.user.update({
      where: { id: userId },
      data: { fcmToken: body.fcmToken },
    });
    return { ok: true };
  }
}