import { defineConfig } from '@playwright/test';

const env = { APK_URL: 'https://example.com/app.apk', GITHUB_URL: 'https://github.com/example/app' };

export default defineConfig({
  testDir: 'tests',
  fullyParallel: true,
  workers: process.env.CI ? 2 : 4,
  retries: process.env.CI ? 1 : 0,
  reporter: 'list',
  use: { baseURL: 'http://localhost:3210', channel: process.env.CI ? undefined : 'chrome' },
  // Run `npm run build` first. The second server has no links set.
  webServer: [
    { command: 'npx next start -p 3210', port: 3210, env },
    { command: 'npx next start -p 3211', port: 3211, env: { APK_URL: '', GITHUB_URL: 'javascript:alert(1)' } },
  ],
});
