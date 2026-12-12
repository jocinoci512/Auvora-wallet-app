import { Controller, Get, HttpCode } from '@nestjs/common';
import { ApiOkResponse, ApiTags } from '@nestjs/swagger';

/**
 * Public identity for the API origin. This is not a health check.
 * Keep the body limited to the product name and official website.
 */
@ApiTags('gateway-root')
@Controller()
export class RootController {
  @Get()
  @HttpCode(200)
  @ApiOkResponse({ description: 'Auvora Wallet API identity' })
  getRoot(): { name: string; website: string } {
    return {
      name: 'Auvora Wallet API',
      website: 'https://auvorawallet.com',
    };
  }
}
