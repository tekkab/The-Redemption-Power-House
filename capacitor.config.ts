import type { CapacitorConfig } from '@capacitor/cli';

const config: CapacitorConfig = {
  appId: 'org.redemptionpowerhouse.app',
  appName: 'The Redemption Power House',
  webDir: 'dist',
  bundledWebRuntime: false,
  backgroundColor: '#102b67',
  server: {
    // Load the live, HTTPS-hosted church app so website deployments update
    // existing installations without requiring another APK download.
    url: 'https://tekkab.github.io/The-Redemption-Power-House/',
    cleartext: false,
    allowNavigation: ['tekkab.github.io'],
  },
  android: {
    allowMixedContent: false,
  },
};

export default config;
