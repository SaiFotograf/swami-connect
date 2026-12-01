import { Injectable, Logger, OnModuleDestroy, OnModuleInit } from '@nestjs/common';
import { ChatGroupType, PrismaClient, UserRole } from '@prisma/client';

@Injectable()
export class PrismaService extends PrismaClient implements OnModuleInit, OnModuleDestroy {
  private readonly logger = new Logger(PrismaService.name);

  async onModuleInit(): Promise<void> {
    await this.$connect();
    await this.seedDefaults();
  }

  async onModuleDestroy(): Promise<void> {
    await this.$disconnect();
  }

  private async seedDefaults(): Promise<void> {
    try {
      const admin = await this.user.upsert({
        where: { mobile: '9999999999' },
        update: {},
        create: {
          fullName: 'Main Admin Swami',
          mobile: '9999999999',
          role: UserRole.ADMIN,
          safetyPinHash: '1234',
        },
      });

      const guruUser = await this.user.upsert({
        where: { mobile: '9888888888' },
        update: {},
        create: {
          fullName: 'Sri Rama Guru Swami',
          mobile: '9888888888',
          role: UserRole.GURU,
          safetyPinHash: '1234',
        },
      });

      let defaultGuru = await this.guruGroup.findFirst({
        where: { guruMobile: '9888888888' },
      });

      if (!defaultGuru) {
        defaultGuru = await this.guruGroup.create({
          data: {
            guruName: 'Sri Rama Guru Swami',
            guruMobile: '9888888888',
            batchName: 'Ayyappa Mandala Batch 1',
            templeLocation: 'Sannidhanam Main Mandapam',
            leaderUserId: guruUser.id,
          },
        });
      }

      let allGroup = await this.chatGroup.findFirst({
        where: { type: ChatGroupType.ALL_SWAMIS },
      });
      if (!allGroup) {
        allGroup = await this.chatGroup.create({
          data: {
            name: 'Swami Connect - All Swamis',
            type: ChatGroupType.ALL_SWAMIS,
          },
        });
      }

      let guruGroupChat = await this.chatGroup.findFirst({
        where: { type: ChatGroupType.GURU_BATCH, guruId: defaultGuru.id },
      });
      if (!guruGroupChat) {
        guruGroupChat = await this.chatGroup.create({
          data: {
            name: `${defaultGuru.batchName} Group`,
            type: ChatGroupType.GURU_BATCH,
            guruId: defaultGuru.id,
          },
        });
      }

      for (const grp of [allGroup, guruGroupChat]) {
        for (const usr of [admin, guruUser]) {
          await this.chatMember.upsert({
            where: { groupId_userId: { groupId: grp.id, userId: usr.id } },
            update: {},
            create: { groupId: grp.id, userId: usr.id, role: usr.role },
          });
        }
      }
      this.logger.log('Swami Connect default seed verified');
    } catch (err) {
      this.logger.warn(`Seed skipped: ${(err as Error).message}`);
    }
  }
}