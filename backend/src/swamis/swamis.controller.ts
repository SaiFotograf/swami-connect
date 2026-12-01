import { Body, Controller, Get, Param, Patch, Post, Query } from '@nestjs/common';
import { AlertType } from '@prisma/client';
import { SwamisService } from './swamis.service';

@Controller('swamis')
export class SwamisController {
  constructor(private readonly swamisService: SwamisService) {}

  @Get('gurus')
  listGuruGroups() {
    return this.swamisService.listGuruGroups();
  }

  @Post('gurus')
  createGuruGroup(
    @Body()
    body: {
      guruName: string;
      guruMobile: string;
      batchName: string;
      templeLocation?: string;
    },
  ) {
    return this.swamisService.createGuruGroup(body);
  }

  @Get()
  listSwamis(@Query('guruId') guruId?: string) {
    return this.swamisService.listSwamis(guruId);
  }

  @Get(':swamiId')
  getSwami(@Param('swamiId') swamiId: string) {
    return this.swamisService.getSwamiById(swamiId);
  }

  @Post('telemetry')
  updateTelemetry(
    @Body()
    body: {
      swamiId: string;
      latitude: number;
      longitude: number;
      batteryPercent: number;
      isCharging?: boolean;
      isGpsOn?: boolean;
    },
  ) {
    return this.swamisService.updateTelemetry(body);
  }

  @Post(':swamiId/alert')
  triggerAlert(
    @Param('swamiId') swamiId: string,
    @Body()
    body: {
      type: AlertType;
      message?: string;
      latitude?: number;
      longitude?: number;
      batteryPercent?: number;
    },
  ) {
    return this.swamisService.triggerSwamiAlert({ swamiId, ...body });
  }

  @Patch(':swamiId/sleep-guard')
  setSleepGuard(
    @Param('swamiId') swamiId: string,
    @Body() body: { armed: boolean },
  ) {
    return this.swamisService.setSleepGuard(swamiId, body.armed);
  }

  @Patch(':swamiId/travel-pass')
  setTravelPass(
    @Param('swamiId') swamiId: string,
    @Body() body: { hours: number },
  ) {
    return this.swamisService.setPoojaTravelPass(swamiId, body.hours);
  }

  @Patch(':swamiId')
  updateSwamiProfile(
    @Param('swamiId') swamiId: string,
    @Body()
    body: {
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
    return this.swamisService.updateSwamiProfile(swamiId, body);
  }

  @Patch('gurus/:guruId')
  updateGuruGroup(
    @Param('guruId') guruId: string,
    @Body()
    body: {
      guruName?: string;
      guruMobile?: string;
      batchName?: string;
      templeLocation?: string | null;
    },
  ) {
    return this.swamisService.updateGuruGroup(guruId, body);
  }
}