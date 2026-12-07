import { Controller, Get } from '@nestjs/common';
import { AppService } from './app.service';

@Controller()
export class AppController {
  constructor(private readonly appService: AppService) {}

  @Get('app-version')
  getAppVersion() {
    return {
      version: process.env.LATEST_APP_VERSION || '1.1.0',
      versionCode: Number(process.env.LATEST_VERSION_CODE || '2'),
      apkUrl: process.env.LATEST_APK_URL || '',
      notes: process.env.LATEST_APP_NOTES || 'Latest safety, siren & alert improvements',
    };
  }

  @Get()
  getHello(): string {
    return this.appService.getHello();
  }
}
