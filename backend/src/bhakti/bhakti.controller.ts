import { Body, Controller, Delete, Get, Param, Patch, Post, Query } from '@nestjs/common';
import { BhaktiService } from './bhakti.service';

@Controller('bhakti')
export class BhaktiController {
  constructor(private readonly bhaktiService: BhaktiService) {}

  @Get()
  list(@Query('category') category?: string) {
    return this.bhaktiService.listAll(category);
  }

  @Post()
  create(@Body() body: Record<string, any>) {
    return this.bhaktiService.create(body);
  }

  @Patch(':id')
  update(@Param('id') id: string, @Body() body: Record<string, any>) {
    return this.bhaktiService.update(id, body);
  }

  @Delete(':id')
  remove(@Param('id') id: string) {
    return this.bhaktiService.remove(id);
  }
}