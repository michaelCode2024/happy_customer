import test from 'node:test';
import assert from 'node:assert/strict';
import { brandImageUrl, resolveOptions } from '../build/modules/config.js';

const official = resolveOptions({
  endpoint: 'https://chat.example.test/',
  inboxKey: 'tongyu-official-support',
});

test('官方支持的顶栏、机器人和真人客服使用各自的图像', () => {
  const custom = { ...official, logoUrl: '/old.png', avatarUrl: '/agent.png' };
  assert.equal(brandImageUrl(custom, 'header'), 'https://chat.example.test/website/logo.png');
  assert.equal(brandImageUrl(custom, 'bot'), 'https://chat.example.test/website/mascot-keenchat-anim.webp');
  assert.equal(brandImageUrl(custom, 'agent'), '/agent.png');
  assert.equal(brandImageUrl(official, 'agent'), brandImageUrl(official, 'header'));
});

test('独立商户保留 Logo、头像及无图标时的回退逻辑', () => {
  const blank = { ...official, inboxKey: 'customer' };
  const custom = { ...blank, logoUrl: '/logo.png', avatarUrl: '/avatar.png' };
  assert.equal(brandImageUrl(custom, 'header'), '/logo.png');
  for (const role of ['agent', 'bot']) {
    assert.equal(brandImageUrl(custom, role), '/avatar.png');
    assert.equal(brandImageUrl({ ...custom, avatarUrl: '' }, role), '/logo.png');
    assert.equal(brandImageUrl(blank, role), '');
  }
});
