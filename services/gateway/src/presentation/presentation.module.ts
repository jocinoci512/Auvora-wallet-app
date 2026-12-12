import { type MiddlewareConsumer, Module, type NestModule } from '@nestjs/common';
import { HealthController } from './http/health.controller';
import { RootController } from './http/root.controller';
import { RequestContextMiddleware } from './middleware/request-context.middleware';

@Module({
  controllers: [HealthController, RootController],
})
export class PresentationModule implements NestModule {
  configure(consumer: MiddlewareConsumer): void {
    consumer.apply(RequestContextMiddleware).forRoutes('*');
  }
}
