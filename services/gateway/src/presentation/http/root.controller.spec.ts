import { RootController } from './root.controller';

describe('RootController', () => {
  it('identifies the public API without infrastructure details', () => {
    const body = new RootController().getRoot();
    expect(body).toEqual({
      name: 'Auvora Wallet API',
      website: 'https://auvorawallet.com',
    });
    expect(Object.keys(body).sort()).toEqual(['name', 'website']);
  });
});
