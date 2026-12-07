import { Injectable, Logger, OnModuleInit } from '@nestjs/common';
import * as fs from 'fs';
import { cert, getApps, initializeApp, ServiceAccount } from 'firebase-admin/app';
import { getMessaging } from 'firebase-admin/messaging';

@Injectable()
export class FcmPushService implements OnModuleInit {
  private readonly logger = new Logger(FcmPushService.name);
  private initialized = false;

  onModuleInit(): void {
    if (getApps().length > 0) {
      this.initialized = true;
      return;
    }
    try {
      const jsonEnv = process.env.FIREBASE_SERVICE_ACCOUNT_JSON?.trim();
      const filePath = process.env.FIREBASE_SERVICE_ACCOUNT_PATH?.trim();
      if (jsonEnv) {
        const parsed = JSON.parse(jsonEnv) as ServiceAccount;
        initializeApp({ credential: cert(parsed) });
        this.initialized = true;
        this.logger.log('Firebase Admin initialized from FIREBASE_SERVICE_ACCOUNT_JSON');
      } else if (filePath && fs.existsSync(filePath)) {
        const parsed = JSON.parse(fs.readFileSync(filePath, 'utf8')) as ServiceAccount;
        initializeApp({ credential: cert(parsed) });
        this.initialized = true;
        this.logger.log(`Firebase Admin initialized from ${filePath}`);
      } else {
        this.logger.warn('Firebase Admin credentials not configured; skipping FCM push');
      }
    } catch (err) {
      this.logger.warn(`Failed to initialize Firebase Admin: ${(err as Error).message}`);
    }
  }

  async sendUrgentAlertPush(
    tokens: Array<string | null | undefined>,
    title: string,
    body: string,
    data: Record<string, string> = {},
  ): Promise<void> {
    if (!this.initialized) return;
    const cleanTokens = Array.from(
      new Set(tokens.map((t) => (t ?? '').trim()).filter((t) => t.length > 0)),
    );
    if (cleanTokens.length === 0) return;

    await Promise.allSettled(
      cleanTokens.map((token) =>
        getMessaging().send({
          token,
          notification: { title, body },
          data,
          android: {
            priority: 'high',
            notification: {
              channelId: 'swami_urgent_alarm_v2',
              sound: 'theft_siren',
              priority: 'max',
              defaultVibrateTimings: true,
            },
          },
        }),
      ),
    );
  }
}